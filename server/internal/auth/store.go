package auth

import (
	"context"
	"errors"
	"time"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

var (
	ErrDeviceNotFound     = errors.New("device not found")
	ErrChallengeInvalid   = errors.New("challenge not found, expired, or already used")
	ErrSessionInvalid     = errors.New("refresh session invalid, expired, or revoked")
)

type UserRecord struct {
	ID        string    `gorm:"column:id;type:uuid;primaryKey"`
	Status    string    `gorm:"column:status"`
	CreatedAt time.Time `gorm:"column:created_at"`
	UpdatedAt time.Time `gorm:"column:updated_at"`
}

func (UserRecord) TableName() string { return "users" }

type DeviceRecord struct {
	ID         string    `gorm:"column:id;type:uuid;primaryKey"`
	UserID     string    `gorm:"column:user_id;type:uuid"`
	Platform   string    `gorm:"column:platform"`
	DeviceName string    `gorm:"column:device_name"`
	PublicKey  string    `gorm:"column:public_key"`
	CreatedAt  time.Time `gorm:"column:created_at"`
	LastSeenAt time.Time `gorm:"column:last_seen_at"`
}

func (DeviceRecord) TableName() string { return "devices" }

type ChallengeRecord struct {
	ID         string     `gorm:"column:id;type:uuid;primaryKey"`
	DeviceID   string     `gorm:"column:device_id;type:uuid"`
	Nonce      string     `gorm:"column:nonce"`
	ExpiresAt  time.Time  `gorm:"column:expires_at"`
	ConsumedAt *time.Time `gorm:"column:consumed_at"`
	CreatedAt  time.Time  `gorm:"column:created_at"`
}

func (ChallengeRecord) TableName() string { return "auth_challenges" }

type SessionRecord struct {
	ID               string     `gorm:"column:id;type:uuid;primaryKey"`
	UserID           string     `gorm:"column:user_id;type:uuid"`
	DeviceID         string     `gorm:"column:device_id;type:uuid"`
	RefreshTokenHash string     `gorm:"column:refresh_token_hash"`
	ExpiresAt        time.Time  `gorm:"column:expires_at"`
	RevokedAt        *time.Time `gorm:"column:revoked_at"`
	CreatedAt        time.Time  `gorm:"column:created_at"`
	LastUsedAt       time.Time  `gorm:"column:last_used_at"`
}

func (SessionRecord) TableName() string { return "auth_sessions" }

type Store interface {
	CreateAnonymousUserAndDevice(ctx context.Context, user UserRecord, device DeviceRecord, session SessionRecord) error
	CreateChallenge(ctx context.Context, challenge ChallengeRecord) error
	GetDevice(ctx context.Context, deviceID string) (DeviceRecord, error)
	ConsumeChallengeAndCreateSession(ctx context.Context, deviceID, challengeID string, now time.Time, session SessionRecord) (DeviceRecord, error)
	RotateRefreshSession(ctx context.Context, oldHash, newHash string, now, newExpiresAt time.Time) (SessionRecord, error)
	RevokeSession(ctx context.Context, sessionID string, now time.Time) error
}

type GormStore struct {
	db *gorm.DB
}

func NewGormStore(db *gorm.DB) *GormStore {
	return &GormStore{db: db}
}

func (s *GormStore) CreateAnonymousUserAndDevice(ctx context.Context, user UserRecord, device DeviceRecord, session SessionRecord) error {
	return s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.Create(&user).Error; err != nil {
			return err
		}
		if err := tx.Create(&device).Error; err != nil {
			return err
		}
		return tx.Create(&session).Error
	})
}

func (s *GormStore) GetDevice(ctx context.Context, deviceID string) (DeviceRecord, error) {
	var dev DeviceRecord
	err := s.db.WithContext(ctx).Where("id = ?", deviceID).First(&dev).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return DeviceRecord{}, ErrDeviceNotFound
	}
	return dev, err
}

func (s *GormStore) CreateChallenge(ctx context.Context, challenge ChallengeRecord) error {
	return s.db.WithContext(ctx).Create(&challenge).Error
}

func (s *GormStore) ConsumeChallengeAndCreateSession(ctx context.Context, deviceID, challengeID string, now time.Time, session SessionRecord) (DeviceRecord, error) {
	var dev DeviceRecord
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var ch ChallengeRecord
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ? AND device_id = ?", challengeID, deviceID).
			First(&ch).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrChallengeInvalid
			}
			return err
		}
		if ch.ConsumedAt != nil || !ch.ExpiresAt.After(now) {
			return ErrChallengeInvalid
		}
		if err := tx.Model(&ChallengeRecord{}).
			Where("id = ?", ch.ID).
			Update("consumed_at", now).Error; err != nil {
			return err
		}
		if err := tx.Where("id = ?", deviceID).First(&dev).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrDeviceNotFound
			}
			return err
		}
		if err := tx.Model(&DeviceRecord{}).
			Where("id = ?", deviceID).
			Update("last_seen_at", now).Error; err != nil {
			return err
		}
		return tx.Create(&session).Error
	})
	return dev, err
}

func (s *GormStore) RotateRefreshSession(ctx context.Context, oldHash, newHash string, now, newExpiresAt time.Time) (SessionRecord, error) {
	var sess SessionRecord
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("refresh_token_hash = ?", oldHash).
			First(&sess).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrSessionInvalid
			}
			return err
		}
		if sess.RevokedAt != nil || !sess.ExpiresAt.After(now) {
			return ErrSessionInvalid
		}
		if err := tx.Model(&SessionRecord{}).
			Where("id = ?", sess.ID).
			Updates(map[string]any{
				"refresh_token_hash": newHash,
				"expires_at":         newExpiresAt,
				"last_used_at":       now,
			}).Error; err != nil {
			return err
		}
		sess.RefreshTokenHash = newHash
		sess.ExpiresAt = newExpiresAt
		sess.LastUsedAt = now
		return nil
	})
	return sess, err
}

func (s *GormStore) RevokeSession(ctx context.Context, sessionID string, now time.Time) error {
	return s.db.WithContext(ctx).
		Model(&SessionRecord{}).
		Where("id = ? AND revoked_at IS NULL", sessionID).
		Update("revoked_at", now).Error
}
