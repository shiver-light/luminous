package session

import (
	"context"
	"crypto/rand"
	"encoding/binary"
	"errors"
	"time"

	"github.com/luminous-photo/luminous/server/internal/auth"
	"github.com/luminous-photo/luminous/server/internal/pairing"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

var (
	ErrNoActivePairing      = errors.New("active pairing required")
	ErrSessionNotFound      = errors.New("shared session not found")
	ErrSessionAlreadyExists = errors.New("shared session already exists for date")
	ErrSessionExpired       = errors.New("shared session expired")
	ErrInvalidTransition    = errors.New("invalid session state transition")
	ErrAlreadyShot          = errors.New("user already recorded shot for this session")
	ErrDateMismatch         = errors.New("local shooting date outside allowed session window")
)

const (
	StatusWaitingPartner = "waiting_partner"
	StatusReady          = "ready"
	StatusInProgress     = "in_progress"
	StatusCompleted      = "completed"
	StatusExpired        = "expired"
)

type SharedSessionRecord struct {
	ID                string     `gorm:"column:id;type:uuid;primaryKey"`
	PairingID         string     `gorm:"column:pairing_id;type:uuid"`
	SessionDate       string     `gorm:"column:session_date"`
	InitiatorUserID   string     `gorm:"column:initiator_user_id;type:uuid"`
	UserAID           string     `gorm:"column:user_a_id;type:uuid"`
	UserBID           string     `gorm:"column:user_b_id;type:uuid"`
	InitiatorTimezone string     `gorm:"column:initiator_timezone"`
	PartnerTimezone   *string    `gorm:"column:partner_timezone"`
	SharedSeed        int64      `gorm:"column:shared_seed"`
	PromptID          string     `gorm:"column:prompt_id"`
	PromptTitle       string     `gorm:"column:prompt_title"`
	PromptType        string     `gorm:"column:prompt_type"`
	CaptureFormat     string     `gorm:"column:capture_format"`
	Status            string     `gorm:"column:status"`
	UserAShotAt       *time.Time `gorm:"column:user_a_shot_at"`
	UserBShotAt       *time.Time `gorm:"column:user_b_shot_at"`
	ExpiresAt         time.Time  `gorm:"column:expires_at"`
	CompletedAt       *time.Time `gorm:"column:completed_at"`
	CreatedAt         time.Time  `gorm:"column:created_at"`
	UpdatedAt         time.Time  `gorm:"column:updated_at"`
}

func (SharedSessionRecord) TableName() string { return "shared_sessions" }

type CreateSessionInput struct {
	UserID        string
	SessionDate   string
	Timezone      string
	PromptID      string
	PromptTitle   string
	PromptType    string
	CaptureFormat string
	SharedSeed    *int64
	Now           time.Time
	ExpiresAt     time.Time
}

type Store interface {
	GetCurrentForUser(ctx context.Context, userID, sessionDate string, now time.Time) (*SharedSessionRecord, error)
	Create(ctx context.Context, input CreateSessionInput) (SharedSessionRecord, error)
	Join(ctx context.Context, sessionID, userID, timezone string, now time.Time) (SharedSessionRecord, error)
	RecordShot(ctx context.Context, sessionID, userID, localDate string, now time.Time) (SharedSessionRecord, error)
}

type GormStore struct {
	db *gorm.DB
}

func NewGormStore(db *gorm.DB) *GormStore {
	return &GormStore{db: db}
}

func (s *GormStore) GetCurrentForUser(ctx context.Context, userID, sessionDate string, now time.Time) (*SharedSessionRecord, error) {
	var p pairing.PairingRecord
	err := s.db.WithContext(ctx).
		Where("status = ? AND (user_a_id = ? OR user_b_id = ?)", "active", userID, userID).
		First(&p).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, ErrNoActivePairing
	}
	if err != nil {
		return nil, err
	}

	var rec SharedSessionRecord
	q := s.db.WithContext(ctx).Where("pairing_id = ?", p.ID)
	if sessionDate != "" {
		q = q.Where("session_date = ?", sessionDate)
	}
	err = q.Order("created_at DESC").First(&rec).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}

	if rec.Status != StatusCompleted && rec.Status != StatusExpired && !rec.ExpiresAt.After(now) {
		_ = s.db.WithContext(ctx).Model(&SharedSessionRecord{}).
			Where("id = ?", rec.ID).
			Updates(map[string]any{"status": StatusExpired, "updated_at": now}).Error
		rec.Status = StatusExpired
		rec.UpdatedAt = now
	}
	return &rec, nil
}

func (s *GormStore) Create(ctx context.Context, input CreateSessionInput) (SharedSessionRecord, error) {
	var created SharedSessionRecord
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var p pairing.PairingRecord
		if err := tx.Where("status = ? AND (user_a_id = ? OR user_b_id = ?)", "active", input.UserID, input.UserID).
			First(&p).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrNoActivePairing
			}
			return err
		}
		if p.UserBID == nil {
			return ErrNoActivePairing
		}

		var existingCount int64
		if err := tx.Model(&SharedSessionRecord{}).
			Where("pairing_id = ? AND session_date = ? AND status <> ?", p.ID, input.SessionDate, StatusExpired).
			Count(&existingCount).Error; err != nil {
			return err
		}
		if existingCount > 0 {
			return ErrSessionAlreadyExists
		}

		id, err := auth.NewUUIDv4()
		if err != nil {
			return err
		}
		seed, err := resolveSeed(input.SharedSeed)
		if err != nil {
			return err
		}
		created = SharedSessionRecord{
			ID:                id,
			PairingID:         p.ID,
			SessionDate:       input.SessionDate,
			InitiatorUserID:   input.UserID,
			UserAID:           p.UserAID,
			UserBID:           *p.UserBID,
			InitiatorTimezone: input.Timezone,
			SharedSeed:        seed,
			PromptID:          input.PromptID,
			PromptTitle:       input.PromptTitle,
			PromptType:        input.PromptType,
			CaptureFormat:     input.CaptureFormat,
			Status:            StatusWaitingPartner,
			ExpiresAt:         input.ExpiresAt,
			CreatedAt:         input.Now,
			UpdatedAt:         input.Now,
		}
		return tx.Create(&created).Error
	})
	return created, err
}

func (s *GormStore) Join(ctx context.Context, sessionID, userID, timezone string, now time.Time) (SharedSessionRecord, error) {
	var rec SharedSessionRecord
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ? AND (user_a_id = ? OR user_b_id = ?)", sessionID, userID, userID).
			First(&rec).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrSessionNotFound
			}
			return err
		}
		if rec.Status == StatusExpired || !rec.ExpiresAt.After(now) {
			return ErrSessionExpired
		}
		if rec.InitiatorUserID == userID {
			return ErrInvalidTransition
		}
		if rec.Status != StatusWaitingPartner {
			return ErrInvalidTransition
		}
		if err := tx.Model(&SharedSessionRecord{}).
			Where("id = ?", rec.ID).
			Updates(map[string]any{
				"partner_timezone": timezone,
				"status":           StatusReady,
				"updated_at":       now,
			}).Error; err != nil {
			return err
		}
		rec.PartnerTimezone = &timezone
		rec.Status = StatusReady
		rec.UpdatedAt = now
		return nil
	})
	return rec, err
}

func (s *GormStore) RecordShot(ctx context.Context, sessionID, userID, localDate string, now time.Time) (SharedSessionRecord, error) {
	var rec SharedSessionRecord
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ? AND (user_a_id = ? OR user_b_id = ?)", sessionID, userID, userID).
			First(&rec).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrSessionNotFound
			}
			return err
		}
		if rec.Status == StatusExpired || !rec.ExpiresAt.After(now) {
			return ErrSessionExpired
		}
		if rec.Status != StatusReady && rec.Status != StatusInProgress {
			return ErrInvalidTransition
		}
		if !IsWithinSessionDateWindow(rec.SessionDate, localDate) {
			return ErrDateMismatch
		}

		updates := map[string]any{"updated_at": now}
		if userID == rec.UserAID {
			if rec.UserAShotAt != nil {
				return ErrAlreadyShot
			}
			updates["user_a_shot_at"] = now
			rec.UserAShotAt = &now
		} else {
			if rec.UserBShotAt != nil {
				return ErrAlreadyShot
			}
			updates["user_b_shot_at"] = now
			rec.UserBShotAt = &now
		}

		if rec.UserAShotAt != nil && rec.UserBShotAt != nil {
			updates["status"] = StatusCompleted
			updates["completed_at"] = now
			rec.Status = StatusCompleted
			rec.CompletedAt = &now
		} else {
			updates["status"] = StatusInProgress
			rec.Status = StatusInProgress
		}
		rec.UpdatedAt = now
		return tx.Model(&SharedSessionRecord{}).Where("id = ?", rec.ID).Updates(updates).Error
	})
	return rec, err
}

func IsWithinSessionDateWindow(sessionDate, localDate string) bool {
	sTime, err1 := time.Parse("2006-01-02", sessionDate)
	lTime, err2 := time.Parse("2006-01-02", localDate)
	if err1 != nil || err2 != nil {
		return false
	}
	diffHours := lTime.Sub(sTime).Hours()
	return diffHours >= -24 && diffHours <= 24
}

func resolveSeed(provided *int64) (int64, error) {
	if provided != nil && *provided != 0 {
		return *provided, nil
	}
	var buf [8]byte
	if _, err := rand.Read(buf[:]); err != nil {
		return 0, err
	}
	// Keep non-negative 63-bit seed for cross-platform JSON/Int64 compatibility
	val := int64(binary.BigEndian.Uint64(buf[:]) & 0x7fffffffffffffff)
	if val == 0 {
		val = 1
	}
	return val, nil
}
