package album

import (
	"context"
	"errors"
	"time"

	"github.com/luminous-photo/luminous/server/internal/auth"
	"github.com/luminous-photo/luminous/server/internal/pairing"
	"github.com/luminous-photo/luminous/server/internal/session"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

var (
	ErrNoActivePairing  = errors.New("active pairing required")
	ErrSessionInvalid   = errors.New("shared session not found or inaccessible")
	ErrArtworkNotFound  = errors.New("shared artwork not found")
)

type SharedArtworkRecord struct {
	ID            string    `gorm:"column:id;type:uuid;primaryKey"`
	PairingID     string    `gorm:"column:pairing_id;type:uuid"`
	SessionID     string    `gorm:"column:session_id;type:uuid"`
	Title         string    `gorm:"column:title"`
	CaptureFormat string    `gorm:"column:capture_format"`
	FilmStockID   string    `gorm:"column:film_stock_id"`
	ChromaHex     string    `gorm:"column:chroma_hex"`
	LeftPhotoID   *string   `gorm:"column:left_photo_id;type:uuid"`
	RightPhotoID  *string   `gorm:"column:right_photo_id;type:uuid"`
	ArtworkDate   string    `gorm:"column:artwork_date"`
	CreatedAt     time.Time `gorm:"column:created_at"`
	UpdatedAt     time.Time `gorm:"column:updated_at"`
}

func (SharedArtworkRecord) TableName() string { return "shared_artworks" }

type PhotoLetterRecord struct {
	ID           string    `gorm:"column:id;type:uuid;primaryKey"`
	ArtworkID    string    `gorm:"column:artwork_id;type:uuid"`
	PairingID    string    `gorm:"column:pairing_id;type:uuid"`
	SenderUserID string    `gorm:"column:sender_user_id;type:uuid"`
	Body         string    `gorm:"column:body"`
	ReplyPhotoID *string   `gorm:"column:reply_photo_id;type:uuid"`
	CreatedAt    time.Time `gorm:"column:created_at"`
}

func (PhotoLetterRecord) TableName() string { return "photo_letters" }

type UpsertArtworkInput struct {
	UserID        string
	SessionID     string
	Title         string
	CaptureFormat string
	FilmStockID   string
	ChromaHex     string
	LeftPhotoID   *string
	RightPhotoID  *string
	ArtworkDate   string
	Now           time.Time
}

type Store interface {
	UpsertArtwork(ctx context.Context, input UpsertArtworkInput) (SharedArtworkRecord, error)
	SyncArtworks(ctx context.Context, userID string, since *time.Time, limit int) ([]SharedArtworkRecord, bool, error)
	AddLetter(ctx context.Context, artworkID, userID, body string, replyPhotoID *string, now time.Time) (PhotoLetterRecord, string, error)
	ListLetters(ctx context.Context, artworkID, userID string) ([]PhotoLetterRecord, error)
}

type GormStore struct {
	db               *gorm.DB
	togetherResolver func(sessionID, userID string) (string, bool, bool)
}

func NewGormStore(db *gorm.DB) *GormStore {
	return &GormStore{db: db}
}

func (s *GormStore) SetTogetherResolver(fn func(sessionID, userID string) (string, bool, bool)) {
	s.togetherResolver = fn
}

func (s *GormStore) UpsertArtwork(ctx context.Context, input UpsertArtworkInput) (SharedArtworkRecord, error) {
	var pairingID string
	var ses session.SharedSessionRecord
	err := s.db.WithContext(ctx).
		Where("id = ? AND (user_a_id = ? OR user_b_id = ?)", input.SessionID, input.UserID, input.UserID).
		First(&ses).Error
	if err == nil {
		pairingID = ses.PairingID
	} else if errors.Is(err, gorm.ErrRecordNotFound) {
		if s.togetherResolver != nil {
			if pid, _, ok := s.togetherResolver(input.SessionID, input.UserID); ok {
				pairingID = pid
			}
		}
		if pairingID == "" {
			return SharedArtworkRecord{}, ErrSessionInvalid
		}
	} else {
		return SharedArtworkRecord{}, err
	}

	id, err := auth.NewUUIDv4()
	if err != nil {
		return SharedArtworkRecord{}, err
	}
	rec := SharedArtworkRecord{
		ID:            id,
		PairingID:     pairingID,
		SessionID:     input.SessionID,
		Title:         input.Title,
		CaptureFormat: input.CaptureFormat,
		FilmStockID:   input.FilmStockID,
		ChromaHex:     input.ChromaHex,
		LeftPhotoID:   input.LeftPhotoID,
		RightPhotoID:  input.RightPhotoID,
		ArtworkDate:   input.ArtworkDate,
		CreatedAt:     input.Now,
		UpdatedAt:     input.Now,
	}
	if err := s.db.WithContext(ctx).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "pairing_id"}, {Name: "session_id"}},
		DoUpdates: clause.AssignmentColumns([]string{"title", "capture_format", "film_stock_id", "chroma_hex", "left_photo_id", "right_photo_id", "artwork_date", "updated_at"}),
	}).Create(&rec).Error; err != nil {
		return SharedArtworkRecord{}, err
	}
	var stored SharedArtworkRecord
	if err := s.db.WithContext(ctx).Where("pairing_id = ? AND session_id = ?", ses.PairingID, ses.ID).First(&stored).Error; err != nil {
		return rec, nil
	}
	return stored, nil
}

func (s *GormStore) SyncArtworks(ctx context.Context, userID string, since *time.Time, limit int) ([]SharedArtworkRecord, bool, error) {
	var p pairing.PairingRecord
	err := s.db.WithContext(ctx).
		Where("status = ? AND (user_a_id = ? OR user_b_id = ?)", "active", userID, userID).
		First(&p).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, false, ErrNoActivePairing
	}
	if err != nil {
		return nil, false, err
	}
	if limit <= 0 || limit > 100 {
		limit = 50
	}

	q := s.db.WithContext(ctx).Where("pairing_id = ?", p.ID)
	if since != nil {
		q = q.Where("updated_at > ?", *since)
	}
	var rows []SharedArtworkRecord
	if err := q.Order("updated_at ASC").Limit(limit + 1).Find(&rows).Error; err != nil {
		return nil, false, err
	}
	hasMore := len(rows) > limit
	if hasMore {
		rows = rows[:limit]
	}
	return rows, hasMore, nil
}

func (s *GormStore) AddLetter(ctx context.Context, artworkID, userID, body string, replyPhotoID *string, now time.Time) (PhotoLetterRecord, string, error) {
	var art SharedArtworkRecord
	if err := s.db.WithContext(ctx).Where("id = ?", artworkID).First(&art).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return PhotoLetterRecord{}, "", ErrArtworkNotFound
		}
		return PhotoLetterRecord{}, "", err
	}

	var p pairing.PairingRecord
	if err := s.db.WithContext(ctx).
		Where("id = ? AND status = ? AND (user_a_id = ? OR user_b_id = ?)", art.PairingID, "active", userID, userID).
		First(&p).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return PhotoLetterRecord{}, "", ErrArtworkNotFound
		}
		return PhotoLetterRecord{}, "", err
	}

	partnerID := p.UserAID
	if p.UserAID == userID && p.UserBID != nil {
		partnerID = *p.UserBID
	}

	id, err := auth.NewUUIDv4()
	if err != nil {
		return PhotoLetterRecord{}, "", err
	}
	rec := PhotoLetterRecord{
		ID:           id,
		ArtworkID:    art.ID,
		PairingID:    art.PairingID,
		SenderUserID: userID,
		Body:         body,
		ReplyPhotoID: replyPhotoID,
		CreatedAt:    now,
	}
	if err := s.db.WithContext(ctx).Create(&rec).Error; err != nil {
		return PhotoLetterRecord{}, "", err
	}
	return rec, partnerID, nil
}

func (s *GormStore) ListLetters(ctx context.Context, artworkID, userID string) ([]PhotoLetterRecord, error) {
	var art SharedArtworkRecord
	if err := s.db.WithContext(ctx).Where("id = ?", artworkID).First(&art).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return nil, ErrArtworkNotFound
		}
		return nil, err
	}

	var p pairing.PairingRecord
	if err := s.db.WithContext(ctx).
		Where("id = ? AND (user_a_id = ? OR user_b_id = ?)", art.PairingID, userID, userID).
		First(&p).Error; err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return nil, ErrArtworkNotFound
		}
		return nil, err
	}

	var rows []PhotoLetterRecord
	if err := s.db.WithContext(ctx).
		Where("artwork_id = ?", art.ID).
		Order("created_at ASC").
		Find(&rows).Error; err != nil {
		return nil, err
	}
	return rows, nil
}
