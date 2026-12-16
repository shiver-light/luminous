package extendedplay

import (
	"context"
	"errors"
	"time"

	"github.com/luminous-photo/luminous/server/internal/auth"
	"github.com/luminous-photo/luminous/server/internal/pairing"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

var (
	ErrNoActivePairing = errors.New("active pairing required")
	ErrNotFound        = errors.New("resource not found")
	ErrConflict        = errors.New("invalid state or expired")
	ErrEmptyPaperBox   = errors.New("shared paper box is empty")
)

type FilmExchangeRecord struct {
	ID               string     `gorm:"column:id;type:uuid;primaryKey"`
	PairingID        string     `gorm:"column:pairing_id;type:uuid"`
	InitiatorUserID  string     `gorm:"column:initiator_user_id;type:uuid"`
	RecipientUserID  string     `gorm:"column:recipient_user_id;type:uuid"`
	InitiatorPhotoID *string    `gorm:"column:initiator_photo_id;type:uuid"`
	RecipientPhotoID *string    `gorm:"column:recipient_photo_id;type:uuid"`
	FilmStockID      string     `gorm:"column:film_stock_id"`
	Status           string     `gorm:"column:status"`
	ExpiresAt        time.Time  `gorm:"column:expires_at"`
	AcceptedAt       *time.Time `gorm:"column:accepted_at"`
	CreatedAt        time.Time  `gorm:"column:created_at"`
}

func (FilmExchangeRecord) TableName() string { return "film_exchanges" }

type SameMomentRecord struct {
	ID              string     `gorm:"column:id;type:uuid;primaryKey"`
	PairingID       string     `gorm:"column:pairing_id;type:uuid"`
	InitiatorUserID string     `gorm:"column:initiator_user_id;type:uuid"`
	UserAID         string     `gorm:"column:user_a_id;type:uuid"`
	UserBID         string     `gorm:"column:user_b_id;type:uuid"`
	PromptTitle     string     `gorm:"column:prompt_title"`
	UserAJoinedAt   *time.Time `gorm:"column:user_a_joined_at"`
	UserBJoinedAt   *time.Time `gorm:"column:user_b_joined_at"`
	Status          string     `gorm:"column:status"`
	ExpiresAt       time.Time  `gorm:"column:expires_at"`
	CreatedAt       time.Time  `gorm:"column:created_at"`
}

func (SameMomentRecord) TableName() string { return "same_moment_windows" }

type PaperBoxRecord struct {
	ID             string    `gorm:"column:id;type:uuid;primaryKey"`
	PairingID      string    `gorm:"column:pairing_id;type:uuid"`
	PaperID        string    `gorm:"column:paper_id"`
	TotalCount     int       `gorm:"column:total_count"`
	RemainingCount int       `gorm:"column:remaining_count"`
	CreatedAt      time.Time `gorm:"column:created_at"`
	UpdatedAt      time.Time `gorm:"column:updated_at"`
}

func (PaperBoxRecord) TableName() string { return "shared_paper_boxes" }

type DelayedLetterRecord struct {
	ID              string    `gorm:"column:id;type:uuid;primaryKey"`
	PairingID       string    `gorm:"column:pairing_id;type:uuid"`
	SenderUserID    string    `gorm:"column:sender_user_id;type:uuid"`
	RecipientUserID string    `gorm:"column:recipient_user_id;type:uuid"`
	Body            string    `gorm:"column:body"`
	PhotoID         *string   `gorm:"column:photo_id;type:uuid"`
	DeliverAt       time.Time `gorm:"column:deliver_at"`
	CreatedAt       time.Time `gorm:"column:created_at"`
}

func (DelayedLetterRecord) TableName() string { return "delayed_letters" }

type Store interface {
	CreateFilmExchange(ctx context.Context, userID, filmStockID string, photoID *string, now, expiresAt time.Time) (FilmExchangeRecord, error)
	AcceptFilmExchange(ctx context.Context, exchangeID, userID string, recipientPhotoID *string, now time.Time) (FilmExchangeRecord, error)
	CreateSameMoment(ctx context.Context, userID, promptTitle string, now, expiresAt time.Time) (SameMomentRecord, error)
	RespondSameMoment(ctx context.Context, momentID, userID string, now time.Time) (SameMomentRecord, error)
	CreatePaperBox(ctx context.Context, userID, paperID string, totalCount int, now time.Time) (PaperBoxRecord, error)
	DrawPaperSheet(ctx context.Context, boxID, userID string, now time.Time) (PaperBoxRecord, error)
	CreateDelayedLetter(ctx context.Context, userID, body string, photoID *string, deliverAt, now time.Time) (DelayedLetterRecord, error)
	ListDelayedLetters(ctx context.Context, userID string) ([]DelayedLetterRecord, error)
}

type GormStore struct {
	db *gorm.DB
}

func NewGormStore(db *gorm.DB) *GormStore {
	return &GormStore{db: db}
}

func activePairing(tx *gorm.DB, userID string) (pairing.PairingRecord, string, error) {
	var p pairing.PairingRecord
	err := tx.Where("status = ? AND (user_a_id = ? OR user_b_id = ?)", "active", userID, userID).First(&p).Error
	if errors.Is(err, gorm.ErrRecordNotFound) || p.UserBID == nil {
		return pairing.PairingRecord{}, "", ErrNoActivePairing
	}
	if err != nil {
		return pairing.PairingRecord{}, "", err
	}
	partnerID := p.UserAID
	if p.UserAID == userID {
		partnerID = *p.UserBID
	}
	return p, partnerID, nil
}

func (s *GormStore) CreateFilmExchange(ctx context.Context, userID, filmStockID string, photoID *string, now, expiresAt time.Time) (FilmExchangeRecord, error) {
	p, partnerID, err := activePairing(s.db.WithContext(ctx), userID)
	if err != nil {
		return FilmExchangeRecord{}, err
	}
	id, err := auth.NewUUIDv4()
	if err != nil {
		return FilmExchangeRecord{}, err
	}
	rec := FilmExchangeRecord{
		ID:               id,
		PairingID:        p.ID,
		InitiatorUserID:  userID,
		RecipientUserID:  partnerID,
		InitiatorPhotoID: photoID,
		FilmStockID:      filmStockID,
		Status:           "offered",
		ExpiresAt:        expiresAt,
		CreatedAt:        now,
	}
	if err := s.db.WithContext(ctx).Create(&rec).Error; err != nil {
		return FilmExchangeRecord{}, err
	}
	return rec, nil
}

func (s *GormStore) AcceptFilmExchange(ctx context.Context, exchangeID, userID string, recipientPhotoID *string, now time.Time) (FilmExchangeRecord, error) {
	var rec FilmExchangeRecord
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ? AND recipient_user_id = ?", exchangeID, userID).
			First(&rec).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrNotFound
			}
			return err
		}
		if rec.Status != "offered" || !rec.ExpiresAt.After(now) {
			return ErrConflict
		}
		if err := tx.Model(&FilmExchangeRecord{}).
			Where("id = ?", rec.ID).
			Updates(map[string]any{
				"recipient_photo_id": recipientPhotoID,
				"status":             "accepted",
				"accepted_at":        now,
			}).Error; err != nil {
			return err
		}
		rec.RecipientPhotoID = recipientPhotoID
		rec.Status = "accepted"
		rec.AcceptedAt = &now
		return nil
	})
	return rec, err
}

func (s *GormStore) CreateSameMoment(ctx context.Context, userID, promptTitle string, now, expiresAt time.Time) (SameMomentRecord, error) {
	p, _, err := activePairing(s.db.WithContext(ctx), userID)
	if err != nil {
		return SameMomentRecord{}, err
	}
	id, err := auth.NewUUIDv4()
	if err != nil {
		return SameMomentRecord{}, err
	}
	rec := SameMomentRecord{
		ID:              id,
		PairingID:       p.ID,
		InitiatorUserID: userID,
		UserAID:         p.UserAID,
		UserBID:         *p.UserBID,
		PromptTitle:     promptTitle,
		Status:          "open",
		ExpiresAt:       expiresAt,
		CreatedAt:       now,
	}
	if userID == p.UserAID {
		rec.UserAJoinedAt = &now
	} else {
		rec.UserBJoinedAt = &now
	}
	if err := s.db.WithContext(ctx).Create(&rec).Error; err != nil {
		return SameMomentRecord{}, err
	}
	return rec, nil
}

func (s *GormStore) RespondSameMoment(ctx context.Context, momentID, userID string, now time.Time) (SameMomentRecord, error) {
	var rec SameMomentRecord
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ? AND (user_a_id = ? OR user_b_id = ?)", momentID, userID, userID).
			First(&rec).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrNotFound
			}
			return err
		}
		if rec.Status == "expired" || !rec.ExpiresAt.After(now) {
			return ErrConflict
		}
		updates := map[string]any{}
		if userID == rec.UserAID && rec.UserAJoinedAt == nil {
			updates["user_a_joined_at"] = now
			rec.UserAJoinedAt = &now
		} else if userID == rec.UserBID && rec.UserBJoinedAt == nil {
			updates["user_b_joined_at"] = now
			rec.UserBJoinedAt = &now
		}
		if rec.UserAJoinedAt != nil && rec.UserBJoinedAt != nil {
			updates["status"] = "matched"
			rec.Status = "matched"
		}
		if len(updates) == 0 {
			return nil
		}
		return tx.Model(&SameMomentRecord{}).Where("id = ?", rec.ID).Updates(updates).Error
	})
	return rec, err
}

func (s *GormStore) CreatePaperBox(ctx context.Context, userID, paperID string, totalCount int, now time.Time) (PaperBoxRecord, error) {
	p, _, err := activePairing(s.db.WithContext(ctx), userID)
	if err != nil {
		return PaperBoxRecord{}, err
	}
	id, err := auth.NewUUIDv4()
	if err != nil {
		return PaperBoxRecord{}, err
	}
	rec := PaperBoxRecord{
		ID:             id,
		PairingID:      p.ID,
		PaperID:        paperID,
		TotalCount:     totalCount,
		RemainingCount: totalCount,
		CreatedAt:      now,
		UpdatedAt:      now,
	}
	if err := s.db.WithContext(ctx).Create(&rec).Error; err != nil {
		return PaperBoxRecord{}, err
	}
	return rec, nil
}

func (s *GormStore) DrawPaperSheet(ctx context.Context, boxID, userID string, now time.Time) (PaperBoxRecord, error) {
	p, _, err := activePairing(s.db.WithContext(ctx), userID)
	if err != nil {
		return PaperBoxRecord{}, err
	}
	var rec PaperBoxRecord
	err = s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ? AND pairing_id = ?", boxID, p.ID).
			First(&rec).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrNotFound
			}
			return err
		}
		if rec.RemainingCount <= 0 {
			return ErrEmptyPaperBox
		}
		rec.RemainingCount--
		rec.UpdatedAt = now
		return tx.Model(&PaperBoxRecord{}).Where("id = ?", rec.ID).Updates(map[string]any{
			"remaining_count": rec.RemainingCount,
			"updated_at":      now,
		}).Error
	})
	return rec, err
}

func (s *GormStore) CreateDelayedLetter(ctx context.Context, userID, body string, photoID *string, deliverAt, now time.Time) (DelayedLetterRecord, error) {
	p, partnerID, err := activePairing(s.db.WithContext(ctx), userID)
	if err != nil {
		return DelayedLetterRecord{}, err
	}
	id, err := auth.NewUUIDv4()
	if err != nil {
		return DelayedLetterRecord{}, err
	}
	rec := DelayedLetterRecord{
		ID:              id,
		PairingID:       p.ID,
		SenderUserID:    userID,
		RecipientUserID: partnerID,
		Body:            body,
		PhotoID:         photoID,
		DeliverAt:       deliverAt,
		CreatedAt:       now,
	}
	if err := s.db.WithContext(ctx).Create(&rec).Error; err != nil {
		return DelayedLetterRecord{}, err
	}
	return rec, nil
}

func (s *GormStore) ListDelayedLetters(ctx context.Context, userID string) ([]DelayedLetterRecord, error) {
	p, _, err := activePairing(s.db.WithContext(ctx), userID)
	if err != nil {
		return nil, err
	}
	var rows []DelayedLetterRecord
	if err := s.db.WithContext(ctx).Where("pairing_id = ?", p.ID).Order("deliver_at ASC").Find(&rows).Error; err != nil {
		return nil, err
	}
	return rows, nil
}
