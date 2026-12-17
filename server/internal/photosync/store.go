package photosync

import (
	"context"
	"errors"
	"time"

	"github.com/luminous-photo/luminous/server/internal/auth"
	"github.com/luminous-photo/luminous/server/internal/session"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

var (
	ErrSessionNotAccessible = errors.New("shared session not found or inaccessible")
	ErrTicketInvalid        = errors.New("upload ticket invalid, expired, or already used")
	ErrPhotoNotFound        = errors.New("shared photo not found")
	ErrPhotoDeveloping      = errors.New("shared photo is still developing")
	ErrPhotoExpired         = errors.New("shared photo expired")
)

type UploadTicketRecord struct {
	ID             string    `gorm:"column:id;type:uuid;primaryKey"`
	SessionID      string    `gorm:"column:session_id;type:uuid"`
	PairingID      string    `gorm:"column:pairing_id;type:uuid"`
	UploaderUserID string    `gorm:"column:uploader_user_id;type:uuid"`
	StorageKey     string    `gorm:"column:storage_key"`
	MaxBytes       int64     `gorm:"column:max_bytes"`
	Status         string    `gorm:"column:status"`
	ExpiresAt      time.Time `gorm:"column:expires_at"`
	CreatedAt      time.Time `gorm:"column:created_at"`
}

func (UploadTicketRecord) TableName() string { return "photo_upload_tickets" }

type SharedPhotoRecord struct {
	ID              string    `gorm:"column:id;type:uuid;primaryKey"`
	SessionID       string    `gorm:"column:session_id;type:uuid"`
	PairingID       string    `gorm:"column:pairing_id;type:uuid"`
	UploaderUserID  string    `gorm:"column:uploader_user_id;type:uuid"`
	IdempotencyKey  string    `gorm:"column:idempotency_key"`
	StorageKey      string    `gorm:"column:storage_key"`
	SizeBytes       int64     `gorm:"column:size_bytes"`
	ContentSHA256   string    `gorm:"column:content_sha256"`
	EncryptionAlg   string    `gorm:"column:encryption_alg"`
	EncryptionNonce string    `gorm:"column:encryption_nonce"`
	HalfFrameSlot   *string   `gorm:"column:half_frame_slot"`
	RenderMeta      *string   `gorm:"column:render_meta"`
	Status          string    `gorm:"column:status"`
	RevealAt        time.Time `gorm:"column:reveal_at"`
	ExpiresAt       time.Time `gorm:"column:expires_at"`
	CreatedAt       time.Time `gorm:"column:created_at"`
}

func (SharedPhotoRecord) TableName() string { return "shared_photos" }

type CompleteUploadInput struct {
	TicketID        string
	UserID          string
	IdempotencyKey  string
	SizeBytes       int64
	ContentSHA256   string
	EncryptionAlg   string
	EncryptionNonce string
	HalfFrameSlot   *string
	RenderMeta      *string
	RevealAt        time.Time
	ExpiresAt       time.Time
	Now             time.Time
}

type Store interface {
	IssueUploadTicket(ctx context.Context, sessionID, userID string, maxBytes int64, now, expiresAt time.Time) (UploadTicketRecord, error)
	GetTicketForUpload(ctx context.Context, ticketID, userID string, now time.Time) (UploadTicketRecord, error)
	FindByIdempotencyKey(ctx context.Context, userID, idempotencyKey string) (*SharedPhotoRecord, error)
	CompleteUpload(ctx context.Context, input CompleteUploadInput) (SharedPhotoRecord, error)
	ListSessionPhotos(ctx context.Context, sessionID, userID string, now time.Time) ([]SharedPhotoRecord, error)
	GetPhotoForUser(ctx context.Context, photoID, userID string, now time.Time) (SharedPhotoRecord, error)
	PurgeExpiredPhotos(ctx context.Context, now time.Time) (int64, error)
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

func (s *GormStore) resolveSessionAccess(ctx context.Context, sessionID, userID string) (string, bool, error) {
	var ses session.SharedSessionRecord
	err := s.db.WithContext(ctx).
		Where("id = ? AND (user_a_id = ? OR user_b_id = ?)", sessionID, userID, userID).
		First(&ses).Error
	if err == nil {
		return ses.PairingID, ses.Status == session.StatusExpired, nil
	}
	if !errors.Is(err, gorm.ErrRecordNotFound) {
		return "", false, err
	}
	if s.togetherResolver != nil {
		if pairingID, expired, ok := s.togetherResolver(sessionID, userID); ok {
			return pairingID, expired, nil
		}
	}
	return "", false, ErrSessionNotAccessible
}

func (s *GormStore) IssueUploadTicket(ctx context.Context, sessionID, userID string, maxBytes int64, now, expiresAt time.Time) (UploadTicketRecord, error) {
	pairingID, expired, err := s.resolveSessionAccess(ctx, sessionID, userID)
	if err != nil {
		return UploadTicketRecord{}, err
	}
	if expired {
		return UploadTicketRecord{}, ErrSessionNotAccessible
	}

	ticketID, err := auth.NewUUIDv4()
	if err != nil {
		return UploadTicketRecord{}, err
	}
	photoID, err := auth.NewUUIDv4()
	if err != nil {
		return UploadTicketRecord{}, err
	}
	key := "sessions/" + sessionID + "/" + photoID + ".enc"
	rec := UploadTicketRecord{
		ID:             ticketID,
		SessionID:      sessionID,
		PairingID:      pairingID,
		UploaderUserID: userID,
		StorageKey:     key,
		MaxBytes:       maxBytes,
		Status:         "issued",
		ExpiresAt:      expiresAt,
		CreatedAt:      now,
	}
	if err := s.db.WithContext(ctx).Create(&rec).Error; err != nil {
		return UploadTicketRecord{}, err
	}
	return rec, nil
}

func (s *GormStore) GetTicketForUpload(ctx context.Context, ticketID, userID string, now time.Time) (UploadTicketRecord, error) {
	var rec UploadTicketRecord
	err := s.db.WithContext(ctx).
		Where("id = ? AND uploader_user_id = ?", ticketID, userID).
		First(&rec).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return UploadTicketRecord{}, ErrTicketInvalid
	}
	if err != nil {
		return UploadTicketRecord{}, err
	}
	if rec.Status != "issued" || !rec.ExpiresAt.After(now) {
		return UploadTicketRecord{}, ErrTicketInvalid
	}
	return rec, nil
}

func (s *GormStore) FindByIdempotencyKey(ctx context.Context, userID, idempotencyKey string) (*SharedPhotoRecord, error) {
	var existing SharedPhotoRecord
	err := s.db.WithContext(ctx).
		Where("uploader_user_id = ? AND idempotency_key = ?", userID, idempotencyKey).
		First(&existing).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &existing, nil
}

func (s *GormStore) CompleteUpload(ctx context.Context, input CompleteUploadInput) (SharedPhotoRecord, error) {
	var out SharedPhotoRecord
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var existing SharedPhotoRecord
		err := tx.Where("uploader_user_id = ? AND idempotency_key = ?", input.UserID, input.IdempotencyKey).
			First(&existing).Error
		if err == nil {
			out = existing
			return nil
		}
		if !errors.Is(err, gorm.ErrRecordNotFound) {
			return err
		}

		var ticket UploadTicketRecord
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ? AND uploader_user_id = ?", input.TicketID, input.UserID).
			First(&ticket).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrTicketInvalid
			}
			return err
		}
		if ticket.Status != "issued" || !ticket.ExpiresAt.After(input.Now) {
			return ErrTicketInvalid
		}
		if err := tx.Model(&UploadTicketRecord{}).Where("id = ?", ticket.ID).Update("status", "used").Error; err != nil {
			return err
		}

		photoID, err := auth.NewUUIDv4()
		if err != nil {
			return err
		}
		status := "developing"
		if !input.RevealAt.After(input.Now) {
			status = "revealed"
		}
		out = SharedPhotoRecord{
			ID:              photoID,
			SessionID:       ticket.SessionID,
			PairingID:       ticket.PairingID,
			UploaderUserID:  input.UserID,
			IdempotencyKey:  input.IdempotencyKey,
			StorageKey:      ticket.StorageKey,
			SizeBytes:       input.SizeBytes,
			ContentSHA256:   input.ContentSHA256,
			EncryptionAlg:   input.EncryptionAlg,
			EncryptionNonce: input.EncryptionNonce,
			HalfFrameSlot:   input.HalfFrameSlot,
			RenderMeta:      input.RenderMeta,
			Status:          status,
			RevealAt:        input.RevealAt,
			ExpiresAt:       input.ExpiresAt,
			CreatedAt:       input.Now,
		}
		return tx.Create(&out).Error
	})
	return out, err
}

func (s *GormStore) ListSessionPhotos(ctx context.Context, sessionID, userID string, now time.Time) ([]SharedPhotoRecord, error) {
	if _, _, err := s.resolveSessionAccess(ctx, sessionID, userID); err != nil {
		return nil, err
	}

	var rows []SharedPhotoRecord
	if err := s.db.WithContext(ctx).
		Where("session_id = ? AND status <> ?", sessionID, "deleted").
		Order("created_at ASC").
		Find(&rows).Error; err != nil {
		return nil, err
	}
	for i := range rows {
		rows[i].Status = EffectiveStatus(rows[i], now)
	}
	return rows, nil
}

func (s *GormStore) GetPhotoForUser(ctx context.Context, photoID, userID string, now time.Time) (SharedPhotoRecord, error) {
	var rec SharedPhotoRecord
	err := s.db.WithContext(ctx).Where("id = ?", photoID).First(&rec).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return SharedPhotoRecord{}, ErrPhotoNotFound
	}
	if err != nil {
		return SharedPhotoRecord{}, err
	}

	if _, _, err := s.resolveSessionAccess(ctx, rec.SessionID, userID); err != nil {
		return SharedPhotoRecord{}, ErrPhotoNotFound
	}

	rec.Status = EffectiveStatus(rec, now)
	return rec, nil
}

func (s *GormStore) PurgeExpiredPhotos(ctx context.Context, now time.Time) (int64, error) {
	res := s.db.WithContext(ctx).
		Model(&SharedPhotoRecord{}).
		Where("expires_at <= ? AND status <> ?", now, "expired").
		Update("status", "expired")
	return res.RowsAffected, res.Error
}

func EffectiveStatus(rec SharedPhotoRecord, now time.Time) string {
	if rec.Status == "deleted" || rec.Status == "expired" || !rec.ExpiresAt.After(now) {
		if rec.Status == "deleted" {
			return "deleted"
		}
		return "expired"
	}
	if !rec.RevealAt.After(now) {
		return "revealed"
	}
	return "developing"
}
