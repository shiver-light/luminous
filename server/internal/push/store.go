package push

import (
	"context"
	"crypto/rand"
	"encoding/json"
	"fmt"
	"slices"
	"sync"
	"time"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

const (
	OutboxStatusPending    = "pending"
	OutboxStatusProcessing = "processing"
	OutboxStatusRetrying   = "retrying"
	OutboxStatusSent       = "sent"
	OutboxStatusFailed     = "failed"
	OutboxStatusCancelled  = "cancelled"
)

type OutboxRecord struct {
	ID              string     `gorm:"column:id;type:uuid;primaryKey"`
	EventID         string     `gorm:"column:event_id"`
	EventType       string     `gorm:"column:event_type"`
	RecipientUserID string     `gorm:"column:recipient_user_id;type:uuid"`
	DeviceID        *string    `gorm:"column:device_id;type:uuid"`
	PairingID       *string    `gorm:"column:pairing_id;type:uuid"`
	SessionID       *string    `gorm:"column:session_id;type:uuid"`
	Revision        int64      `gorm:"column:revision"`
	Payload         string     `gorm:"column:payload;type:jsonb"`
	Status          string     `gorm:"column:status"`
	RetryCount      int        `gorm:"column:retry_count"`
	NextRetryAt     time.Time  `gorm:"column:next_retry_at"`
	CreatedAt       time.Time  `gorm:"column:created_at"`
	SentAt          *time.Time `gorm:"column:sent_at"`
	LastError       string     `gorm:"column:last_error"`
}

func (OutboxRecord) TableName() string { return "push_outbox" }

type TokenStore interface {
	UpsertToken(ctx context.Context, rec DevicePushTokenRecord) error
	DisableToken(ctx context.Context, deviceID, userID string, now time.Time) error
}

type Store interface {
	TokenStore
	ListEnabledTokensForUser(ctx context.Context, userID string) ([]DevicePushTokenRecord, error)
	GetTokenByDeviceID(ctx context.Context, deviceID string) (*DevicePushTokenRecord, error)
	MarkTokenSuccess(ctx context.Context, deviceID string, now time.Time) error
	MarkTokenFailure(ctx context.Context, deviceID string, errCode string, disable bool, now time.Time) error

	EnqueueOutbox(ctx context.Context, rows []OutboxRecord) error
	ResetProcessingOutbox(ctx context.Context, now time.Time) error
	ClaimDueOutbox(ctx context.Context, now time.Time, limit int) ([]OutboxRecord, error)
	MarkOutboxSent(ctx context.Context, id string, now time.Time) error
	MarkOutboxRetry(ctx context.Context, id string, retryCount int, nextRetryAt time.Time, lastError string) error
	MarkOutboxFailed(ctx context.Context, id string, lastError string) error
	MarkOutboxCancelled(ctx context.Context, id string, reason string) error
	CancelPendingForPairing(ctx context.Context, pairingID string) error
	IsEventSuperseded(ctx context.Context, row OutboxRecord) (bool, string)
}

type GormStore struct {
	db *gorm.DB
}

func NewGormStore(db *gorm.DB) *GormStore {
	return &GormStore{db: db}
}

func (s *GormStore) UpsertToken(ctx context.Context, rec DevicePushTokenRecord) error {
	if rec.CreatedAt.IsZero() {
		rec.CreatedAt = rec.UpdatedAt
	}
	return s.db.WithContext(ctx).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "device_id"}},
		DoUpdates: clause.AssignmentColumns([]string{"user_id", "platform", "provider", "push_token", "environment", "enabled", "updated_at", "last_error"}),
	}).Create(&rec).Error
}

func (s *GormStore) DisableToken(ctx context.Context, deviceID, userID string, now time.Time) error {
	return s.db.WithContext(ctx).
		Model(&DevicePushTokenRecord{}).
		Where("device_id = ? AND user_id = ?", deviceID, userID).
		Updates(map[string]any{"enabled": false, "updated_at": now}).Error
}

func (s *GormStore) ListEnabledTokensForUser(ctx context.Context, userID string) ([]DevicePushTokenRecord, error) {
	var rows []DevicePushTokenRecord
	err := s.db.WithContext(ctx).
		Where("user_id = ? AND enabled = ?", userID, true).
		Order("updated_at DESC").
		Find(&rows).Error
	return rows, err
}

func (s *GormStore) GetTokenByDeviceID(ctx context.Context, deviceID string) (*DevicePushTokenRecord, error) {
	var rec DevicePushTokenRecord
	err := s.db.WithContext(ctx).Where("device_id = ?", deviceID).Take(&rec).Error
	if err != nil {
		if err == gorm.ErrRecordNotFound {
			return nil, nil
		}
		return nil, err
	}
	return &rec, nil
}

func (s *GormStore) MarkTokenSuccess(ctx context.Context, deviceID string, now time.Time) error {
	return s.db.WithContext(ctx).
		Model(&DevicePushTokenRecord{}).
		Where("device_id = ?", deviceID).
		Updates(map[string]any{
			"last_success_at": now,
			"last_error":      "",
			"updated_at":      now,
		}).Error
}

func (s *GormStore) MarkTokenFailure(ctx context.Context, deviceID string, errCode string, disable bool, now time.Time) error {
	updates := map[string]any{
		"last_failure_at": now,
		"last_error":      errCode,
		"updated_at":      now,
	}
	if disable {
		updates["enabled"] = false
	}
	return s.db.WithContext(ctx).
		Model(&DevicePushTokenRecord{}).
		Where("device_id = ?", deviceID).
		Updates(updates).Error
}

func (s *GormStore) EnqueueOutbox(ctx context.Context, rows []OutboxRecord) error {
	if len(rows) == 0 {
		return nil
	}
	return s.db.WithContext(ctx).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "event_id"}, {Name: "device_id"}},
		DoNothing: true,
	}).Create(&rows).Error
}

func (s *GormStore) ResetProcessingOutbox(ctx context.Context, now time.Time) error {
	return s.db.WithContext(ctx).
		Model(&OutboxRecord{}).
		Where("status = ?", OutboxStatusProcessing).
		Updates(map[string]any{
			"status":        OutboxStatusPending,
			"next_retry_at": now,
		}).Error
}

func (s *GormStore) ClaimDueOutbox(ctx context.Context, now time.Time, limit int) ([]OutboxRecord, error) {
	if limit <= 0 {
		limit = 20
	}
	var claimed []OutboxRecord
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var rows []OutboxRecord
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE", Options: "SKIP LOCKED"}).
			Where("status IN ? AND next_retry_at <= ?", []string{OutboxStatusPending, OutboxStatusRetrying}, now).
			Order("created_at ASC").
			Limit(limit).
			Find(&rows).Error; err != nil {
			return err
		}
		if len(rows) == 0 {
			return nil
		}
		ids := make([]string, 0, len(rows))
		for _, r := range rows {
			ids = append(ids, r.ID)
		}
		if err := tx.Model(&OutboxRecord{}).
			Where("id IN ?", ids).
			Update("status", OutboxStatusProcessing).Error; err != nil {
			return err
		}
		for i := range rows {
			rows[i].Status = OutboxStatusProcessing
		}
		claimed = rows
		return nil
	})
	return claimed, err
}

func (s *GormStore) MarkOutboxSent(ctx context.Context, id string, now time.Time) error {
	return s.db.WithContext(ctx).
		Model(&OutboxRecord{}).
		Where("id = ?", id).
		Updates(map[string]any{
			"status":     OutboxStatusSent,
			"sent_at":    now,
			"last_error": "",
		}).Error
}

func (s *GormStore) MarkOutboxRetry(ctx context.Context, id string, retryCount int, nextRetryAt time.Time, lastError string) error {
	return s.db.WithContext(ctx).
		Model(&OutboxRecord{}).
		Where("id = ?", id).
		Updates(map[string]any{
			"status":        OutboxStatusRetrying,
			"retry_count":   retryCount,
			"next_retry_at": nextRetryAt,
			"last_error":    lastError,
		}).Error
}

func (s *GormStore) MarkOutboxFailed(ctx context.Context, id string, lastError string) error {
	return s.db.WithContext(ctx).
		Model(&OutboxRecord{}).
		Where("id = ?", id).
		Updates(map[string]any{
			"status":     OutboxStatusFailed,
			"last_error": lastError,
		}).Error
}

func (s *GormStore) MarkOutboxCancelled(ctx context.Context, id string, reason string) error {
	return s.db.WithContext(ctx).
		Model(&OutboxRecord{}).
		Where("id = ?", id).
		Updates(map[string]any{
			"status":     OutboxStatusCancelled,
			"last_error": reason,
		}).Error
}

func (s *GormStore) CancelPendingForPairing(ctx context.Context, pairingID string) error {
	if pairingID == "" {
		return nil
	}
	return s.db.WithContext(ctx).
		Model(&OutboxRecord{}).
		Where("pairing_id = ? AND event_type <> ? AND status IN ?", pairingID, EventPairingDissolved, []string{OutboxStatusPending, OutboxStatusRetrying, OutboxStatusProcessing}).
		Updates(map[string]any{
			"status":     OutboxStatusCancelled,
			"last_error": "pairing_dissolved",
		}).Error
}

func (s *GormStore) IsEventSuperseded(ctx context.Context, row OutboxRecord) (bool, string) {
	if row.EventType != EventPairingDissolved && row.PairingID != nil && *row.PairingID != "" {
		var status string
		if err := s.db.WithContext(ctx).Table("pairings").Select("status").Where("id = ?", *row.PairingID).Scan(&status).Error; err == nil && status != "" && status != "active" {
			return true, "pairing_inactive"
		}
	}
	if (row.EventType == EventPromptSelected || row.EventType == EventPromptReset) && row.SessionID != nil && *row.SessionID != "" && row.Revision > 0 {
		var rev int64
		if err := s.db.WithContext(ctx).Table("shared_sessions").Select("revision").Where("id = ?", *row.SessionID).Scan(&rev).Error; err == nil && rev > row.Revision {
			return true, "superseded_by_newer_revision"
		}
	}
	return false, ""
}

// MemoryStore provides an in-memory push Store for unit tests without a database.
type MemoryStore struct {
	mu     sync.Mutex
	tokens map[string]DevicePushTokenRecord
	outbox []OutboxRecord
}

func NewMemoryStore() *MemoryStore {
	return &MemoryStore{
		tokens: make(map[string]DevicePushTokenRecord),
	}
}

func (m *MemoryStore) UpsertToken(_ context.Context, rec DevicePushTokenRecord) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if rec.CreatedAt.IsZero() {
		if existing, ok := m.tokens[rec.DeviceID]; ok && !existing.CreatedAt.IsZero() {
			rec.CreatedAt = existing.CreatedAt
		} else {
			rec.CreatedAt = rec.UpdatedAt
		}
	}
	m.tokens[rec.DeviceID] = rec
	return nil
}

func (m *MemoryStore) DisableToken(_ context.Context, deviceID, userID string, now time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if rec, ok := m.tokens[deviceID]; ok && rec.UserID == userID {
		rec.Enabled = false
		rec.UpdatedAt = now
		m.tokens[deviceID] = rec
	}
	return nil
}

func (m *MemoryStore) ListEnabledTokensForUser(_ context.Context, userID string) ([]DevicePushTokenRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	var out []DevicePushTokenRecord
	for _, rec := range m.tokens {
		if rec.UserID == userID && rec.Enabled {
			out = append(out, rec)
		}
	}
	return out, nil
}

func (m *MemoryStore) GetTokenByDeviceID(_ context.Context, deviceID string) (*DevicePushTokenRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	rec, ok := m.tokens[deviceID]
	if !ok {
		return nil, nil
	}
	copyRec := rec
	return &copyRec, nil
}

func (m *MemoryStore) MarkTokenSuccess(_ context.Context, deviceID string, now time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if rec, ok := m.tokens[deviceID]; ok {
		rec.LastSuccessAt = &now
		rec.LastError = ""
		rec.UpdatedAt = now
		m.tokens[deviceID] = rec
	}
	return nil
}

func (m *MemoryStore) MarkTokenFailure(_ context.Context, deviceID string, errCode string, disable bool, now time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if rec, ok := m.tokens[deviceID]; ok {
		rec.LastFailureAt = &now
		rec.LastError = errCode
		rec.UpdatedAt = now
		if disable {
			rec.Enabled = false
		}
		m.tokens[deviceID] = rec
	}
	return nil
}

func (m *MemoryStore) EnqueueOutbox(_ context.Context, rows []OutboxRecord) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, row := range rows {
		dup := false
		for _, existing := range m.outbox {
			if existing.EventID == row.EventID && ptrStr(existing.DeviceID) == ptrStr(row.DeviceID) {
				dup = true
				break
			}
		}
		if !dup {
			if row.ID == "" {
				row.ID = newUUIDv4()
			}
			m.outbox = append(m.outbox, row)
		}
	}
	return nil
}

func (m *MemoryStore) ResetProcessingOutbox(_ context.Context, now time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	for i := range m.outbox {
		if m.outbox[i].Status == OutboxStatusProcessing {
			m.outbox[i].Status = OutboxStatusPending
			m.outbox[i].NextRetryAt = now
		}
	}
	return nil
}

func (m *MemoryStore) ClaimDueOutbox(_ context.Context, now time.Time, limit int) ([]OutboxRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	var claimed []OutboxRecord
	for i := range m.outbox {
		if len(claimed) >= limit {
			break
		}
		st := m.outbox[i].Status
		if (st == OutboxStatusPending || st == OutboxStatusRetrying) && !m.outbox[i].NextRetryAt.After(now) {
			m.outbox[i].Status = OutboxStatusProcessing
			claimed = append(claimed, m.outbox[i])
		}
	}
	return claimed, nil
}

func (m *MemoryStore) MarkOutboxSent(_ context.Context, id string, now time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	for i := range m.outbox {
		if m.outbox[i].ID == id {
			m.outbox[i].Status = OutboxStatusSent
			m.outbox[i].SentAt = &now
			m.outbox[i].LastError = ""
		}
	}
	return nil
}

func (m *MemoryStore) MarkOutboxRetry(_ context.Context, id string, retryCount int, nextRetryAt time.Time, lastError string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	for i := range m.outbox {
		if m.outbox[i].ID == id {
			m.outbox[i].Status = OutboxStatusRetrying
			m.outbox[i].RetryCount = retryCount
			m.outbox[i].NextRetryAt = nextRetryAt
			m.outbox[i].LastError = lastError
		}
	}
	return nil
}

func (m *MemoryStore) MarkOutboxFailed(_ context.Context, id string, lastError string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	for i := range m.outbox {
		if m.outbox[i].ID == id {
			m.outbox[i].Status = OutboxStatusFailed
			m.outbox[i].LastError = lastError
		}
	}
	return nil
}

func (m *MemoryStore) MarkOutboxCancelled(_ context.Context, id string, reason string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	for i := range m.outbox {
		if m.outbox[i].ID == id {
			m.outbox[i].Status = OutboxStatusCancelled
			m.outbox[i].LastError = reason
		}
	}
	return nil
}

func (m *MemoryStore) CancelPendingForPairing(_ context.Context, pairingID string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	for i := range m.outbox {
		if ptrStr(m.outbox[i].PairingID) == pairingID &&
			m.outbox[i].EventType != EventPairingDissolved &&
			slices.Contains([]string{OutboxStatusPending, OutboxStatusRetrying, OutboxStatusProcessing}, m.outbox[i].Status) {
			m.outbox[i].Status = OutboxStatusCancelled
			m.outbox[i].LastError = "pairing_dissolved"
		}
	}
	return nil
}

func (m *MemoryStore) IsEventSuperseded(_ context.Context, _ OutboxRecord) (bool, string) {
	return false, ""
}

func (m *MemoryStore) SnapshotOutbox() []OutboxRecord {
	m.mu.Lock()
	defer m.mu.Unlock()
	cp := make([]OutboxRecord, len(m.outbox))
	copy(cp, m.outbox)
	return cp
}

func ptrStr(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}

func marshalEventPayload(ev PartnerPushEvent) string {
	b, _ := json.Marshal(ev)
	return string(b)
}

func newUUIDv4() string {
	var b [16]byte
	_, _ = rand.Read(b[:])
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	return fmt.Sprintf("%08x-%04x-%04x-%04x-%012x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:16])
}
