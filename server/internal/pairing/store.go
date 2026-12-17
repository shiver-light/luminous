package pairing

import (
	"context"
	"crypto/rand"
	"errors"
	"math/big"
	"strings"
	"time"

	"github.com/luminous-photo/luminous/server/internal/auth"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

var (
	ErrAlreadyPaired   = errors.New("user already has an active pairing")
	ErrInviteNotFound  = errors.New("invite code not found or expired")
	ErrCannotJoinSelf  = errors.New("cannot join your own invite code")
	ErrNoActivePairing = errors.New("no active or pending pairing found")
)

const inviteAlphabet = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"

type PartnerProfile struct {
	Nickname      *string `json:"nickname"`
	BirthdayYear  *int    `json:"birthdayYear"`
	BirthdayMonth *int    `json:"birthdayMonth"`
	BirthdayDay   *int    `json:"birthdayDay"`
	ShareBirthday bool    `json:"shareBirthday"`
}

type PairingRecord struct {
	ID          string     `gorm:"column:id;type:uuid;primaryKey"`
	UserAID     string     `gorm:"column:user_a_id;type:uuid"`
	UserBID     *string    `gorm:"column:user_b_id;type:uuid"`
	InviteCode  string     `gorm:"column:invite_code"`
	Status      string     `gorm:"column:status"`
	ExpiresAt   time.Time  `gorm:"column:expires_at"`
	PairedAt    *time.Time `gorm:"column:paired_at"`
	DissolvedAt *time.Time `gorm:"column:dissolved_at"`
	CreatedAt   time.Time  `gorm:"column:created_at"`
}

func (PairingRecord) TableName() string { return "pairings" }

type Store interface {
	GetCurrentForUser(ctx context.Context, userID string, now time.Time) (*PairingRecord, error)
	CreateInvite(ctx context.Context, userID string, now, expiresAt time.Time) (PairingRecord, error)
	JoinInvite(ctx context.Context, userID, inviteCode string, now time.Time) (PairingRecord, error)
	DissolveForUser(ctx context.Context, userID string, now time.Time) (PairingRecord, error)
}

type GormStore struct {
	db *gorm.DB
}

func NewGormStore(db *gorm.DB) *GormStore {
	return &GormStore{db: db}
}

func (s *GormStore) GetCurrentForUser(ctx context.Context, userID string, now time.Time) (*PairingRecord, error) {
	var active PairingRecord
	err := s.db.WithContext(ctx).
		Where("status = ? AND (user_a_id = ? OR user_b_id = ?)", "active", userID, userID).
		First(&active).Error
	if err == nil {
		return &active, nil
	}
	if !errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, err
	}

	var pending PairingRecord
	err = s.db.WithContext(ctx).
		Where("status = ? AND user_a_id = ? AND expires_at > ?", "pending", userID, now).
		Order("created_at DESC").
		First(&pending).Error
	if err == nil {
		return &pending, nil
	}
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	return nil, err
}

func (s *GormStore) CreateInvite(ctx context.Context, userID string, now, expiresAt time.Time) (PairingRecord, error) {
	var created PairingRecord
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var count int64
		if err := tx.Model(&PairingRecord{}).
			Where("status = ? AND (user_a_id = ? OR user_b_id = ?)", "active", userID, userID).
			Count(&count).Error; err != nil {
			return err
		}
		if count > 0 {
			return ErrAlreadyPaired
		}

		// Cancel any prior pending invites from this user
		if err := tx.Model(&PairingRecord{}).
			Where("status = ? AND user_a_id = ?", "pending", userID).
			Updates(map[string]any{
				"status":       "dissolved",
				"dissolved_at": now,
			}).Error; err != nil {
			return err
		}

		id, err := auth.NewUUIDv4()
		if err != nil {
			return err
		}
		code, err := GenerateInviteCode(8)
		if err != nil {
			return err
		}
		created = PairingRecord{
			ID:         id,
			UserAID:    userID,
			InviteCode: code,
			Status:     "pending",
			ExpiresAt:  expiresAt,
			CreatedAt:  now,
		}
		return tx.Create(&created).Error
	})
	return created, err
}

func (s *GormStore) JoinInvite(ctx context.Context, userID, inviteCode string, now time.Time) (PairingRecord, error) {
	normalized := NormalizeInviteCode(inviteCode)
	var joined PairingRecord
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var myActive int64
		if err := tx.Model(&PairingRecord{}).
			Where("status = ? AND (user_a_id = ? OR user_b_id = ?)", "active", userID, userID).
			Count(&myActive).Error; err != nil {
			return err
		}
		if myActive > 0 {
			return ErrAlreadyPaired
		}

		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("invite_code = ? AND status = ?", normalized, "pending").
			First(&joined).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrInviteNotFound
			}
			return err
		}
		if !joined.ExpiresAt.After(now) {
			return ErrInviteNotFound
		}
		if joined.UserAID == userID {
			return ErrCannotJoinSelf
		}

		var partnerActive int64
		if err := tx.Model(&PairingRecord{}).
			Where("status = ? AND (user_a_id = ? OR user_b_id = ?)", "active", joined.UserAID, joined.UserAID).
			Count(&partnerActive).Error; err != nil {
			return err
		}
		if partnerActive > 0 {
			return ErrAlreadyPaired
		}

		// Dissolve joiner's own pending invites if any
		if err := tx.Model(&PairingRecord{}).
			Where("status = ? AND user_a_id = ?", "pending", userID).
			Updates(map[string]any{
				"status":       "dissolved",
				"dissolved_at": now,
			}).Error; err != nil {
			return err
		}

		if err := tx.Model(&PairingRecord{}).
			Where("id = ?", joined.ID).
			Updates(map[string]any{
				"user_b_id": userID,
				"status":    "active",
				"paired_at": now,
			}).Error; err != nil {
			return err
		}
		joined.UserBID = &userID
		joined.Status = "active"
		joined.PairedAt = &now
		return nil
	})
	return joined, err
}

func (s *GormStore) DissolveForUser(ctx context.Context, userID string, now time.Time) (PairingRecord, error) {
	var rec PairingRecord
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("status IN (?, ?) AND (user_a_id = ? OR user_b_id = ?)", "active", "pending", userID, userID).
			Order("created_at DESC").
			First(&rec).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrNoActivePairing
			}
			return err
		}
		if err := tx.Model(&PairingRecord{}).
			Where("id = ?", rec.ID).
			Updates(map[string]any{
				"status":       "dissolved",
				"dissolved_at": now,
			}).Error; err != nil {
			return err
		}
		// Revoke birthday sharing authorization for both participants on dissolve.
		userIDs := []string{rec.UserAID}
		if rec.UserBID != nil && *rec.UserBID != "" {
			userIDs = append(userIDs, *rec.UserBID)
		}
		if err := tx.Exec(
			"UPDATE users SET share_birthday = FALSE, profile_revision = profile_revision + 1, updated_at = ? WHERE id IN ?",
			now,
			userIDs,
		).Error; err != nil {
			return err
		}
		rec.Status = "dissolved"
		rec.DissolvedAt = &now
		return nil
	})
	return rec, err
}

func (s *GormStore) GetPartnerProfile(ctx context.Context, partnerUserID string) (*PartnerProfile, error) {
	var row struct {
		Nickname      *string `gorm:"column:nickname"`
		BirthdayYear  *int    `gorm:"column:birthday_year"`
		BirthdayMonth *int    `gorm:"column:birthday_month"`
		BirthdayDay   *int    `gorm:"column:birthday_day"`
		ShareBirthday bool    `gorm:"column:share_birthday"`
	}
	if err := s.db.WithContext(ctx).
		Table("users").
		Select("nickname, birthday_year, birthday_month, birthday_day, share_birthday").
		Where("id = ?", partnerUserID).
		First(&row).Error; err != nil {
		return nil, err
	}
	shared := row.ShareBirthday && row.BirthdayMonth != nil && row.BirthdayDay != nil
	var bYear *int
	var bMonth *int
	var bDay *int
	if shared {
		bYear = row.BirthdayYear
		bMonth = row.BirthdayMonth
		bDay = row.BirthdayDay
	}
	return &PartnerProfile{
		Nickname:      row.Nickname,
		BirthdayYear:  bYear,
		BirthdayMonth: bMonth,
		BirthdayDay:   bDay,
		ShareBirthday: shared,
	}, nil
}

func NormalizeInviteCode(raw string) string {
	cleaned := strings.ToUpper(strings.TrimSpace(raw))
	return strings.ReplaceAll(cleaned, "-", "")
}

func GenerateInviteCode(length int) (string, error) {
	var sb strings.Builder
	max := big.NewInt(int64(len(inviteAlphabet)))
	for i := 0; i < length; i++ {
		n, err := rand.Int(rand.Reader, max)
		if err != nil {
			return "", err
		}
		sb.WriteByte(inviteAlphabet[n.Int64()])
	}
	return sb.String(), nil
}
