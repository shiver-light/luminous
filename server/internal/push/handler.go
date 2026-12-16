package push

import (
	"context"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/middleware"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

type DevicePushTokenRecord struct {
	DeviceID    string    `gorm:"column:device_id;type:uuid;primaryKey"`
	UserID      string    `gorm:"column:user_id;type:uuid"`
	Platform    string    `gorm:"column:platform"`
	Provider    string    `gorm:"column:provider"`
	PushToken   string    `gorm:"column:push_token"`
	Environment string    `gorm:"column:environment"`
	Enabled     bool      `gorm:"column:enabled"`
	UpdatedAt   time.Time `gorm:"column:updated_at"`
}

func (DevicePushTokenRecord) TableName() string { return "device_push_tokens" }

type Dispatcher interface {
	NotifyUser(ctx context.Context, userID, title, body string, data map[string]string) error
}

type NoopDispatcher struct{}

func (NoopDispatcher) NotifyUser(context.Context, string, string, string, map[string]string) error {
	return nil
}

type Store interface {
	UpsertToken(ctx context.Context, rec DevicePushTokenRecord) error
	DisableToken(ctx context.Context, deviceID, userID string, now time.Time) error
}

type GormStore struct {
	db *gorm.DB
}

func NewGormStore(db *gorm.DB) *GormStore {
	return &GormStore{db: db}
}

func (s *GormStore) UpsertToken(ctx context.Context, rec DevicePushTokenRecord) error {
	return s.db.WithContext(ctx).Clauses(clause.OnConflict{
		Columns:   []clause.Column{{Name: "device_id"}},
		DoUpdates: clause.AssignmentColumns([]string{"user_id", "platform", "provider", "push_token", "environment", "enabled", "updated_at"}),
	}).Create(&rec).Error
}

func (s *GormStore) DisableToken(ctx context.Context, deviceID, userID string, now time.Time) error {
	return s.db.WithContext(ctx).
		Model(&DevicePushTokenRecord{}).
		Where("device_id = ? AND user_id = ?", deviceID, userID).
		Updates(map[string]any{"enabled": false, "updated_at": now}).Error
}

type Handler struct {
	store Store
	now   func() time.Time
}

func NewHandler(store Store, now func() time.Time) *Handler {
	if now == nil {
		now = func() time.Time { return time.Now().UTC() }
	}
	return &Handler{store: store, now: now}
}

type registerTokenRequest struct {
	Platform    string `json:"platform"`
	Provider    string `json:"provider"`
	PushToken   string `json:"pushToken"`
	Environment string `json:"environment"`
}

func (h *Handler) RegisterToken(c *gin.Context) {
	var req registerTokenRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_request_body", "requestId": middleware.GetRequestID(c)})
		return
	}
	platform := strings.ToLower(strings.TrimSpace(req.Platform))
	provider := strings.ToLower(strings.TrimSpace(req.Provider))
	token := strings.TrimSpace(req.PushToken)
	env := strings.ToLower(strings.TrimSpace(req.Environment))
	if env == "" {
		env = "sandbox"
	}
	if (platform != "ios" && platform != "android") || (provider != "apns" && provider != "fcm") || token == "" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_push_token_payload", "requestId": middleware.GetRequestID(c)})
		return
	}
	if env != "sandbox" && env != "production" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_push_environment", "requestId": middleware.GetRequestID(c)})
		return
	}

	now := h.now().UTC()
	rec := DevicePushTokenRecord{
		DeviceID:    middleware.GetAuthDeviceID(c),
		UserID:      middleware.GetAuthUserID(c),
		Platform:    platform,
		Provider:    provider,
		PushToken:   token,
		Environment: env,
		Enabled:     true,
		UpdatedAt:   now,
	}
	if err := h.store.UpsertToken(c.Request.Context(), rec); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "push_register_failed", "requestId": middleware.GetRequestID(c)})
		return
	}
	c.JSON(http.StatusOK, gin.H{
		"code": 0,
		"data": gin.H{
			"deviceId":    rec.DeviceID,
			"platform":    rec.Platform,
			"provider":    rec.Provider,
			"environment": rec.Environment,
			"enabled":     true,
		},
		"requestId": middleware.GetRequestID(c),
	})
}

func (h *Handler) UnregisterToken(c *gin.Context) {
	if err := h.store.DisableToken(c.Request.Context(), middleware.GetAuthDeviceID(c), middleware.GetAuthUserID(c), h.now().UTC()); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "push_disable_failed", "requestId": middleware.GetRequestID(c)})
		return
	}
	c.JSON(http.StatusOK, gin.H{
		"code":      0,
		"data":      gin.H{"enabled": false},
		"requestId": middleware.GetRequestID(c),
	})
}
