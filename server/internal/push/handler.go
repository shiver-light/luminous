package push

import (
	"context"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/middleware"
)

type DevicePushTokenRecord struct {
	DeviceID      string     `gorm:"column:device_id;type:uuid;primaryKey"`
	UserID        string     `gorm:"column:user_id;type:uuid"`
	Platform      string     `gorm:"column:platform"`
	Provider      string     `gorm:"column:provider"`
	PushToken     string     `gorm:"column:push_token"`
	Environment   string     `gorm:"column:environment"`
	Enabled       bool       `gorm:"column:enabled"`
	CreatedAt     time.Time  `gorm:"column:created_at"`
	UpdatedAt     time.Time  `gorm:"column:updated_at"`
	LastSuccessAt *time.Time `gorm:"column:last_success_at"`
	LastFailureAt *time.Time `gorm:"column:last_failure_at"`
	LastError     string     `gorm:"column:last_error"`
}

func (DevicePushTokenRecord) TableName() string { return "device_push_tokens" }

type Dispatcher interface {
	NotifyUser(ctx context.Context, userID, title, body string, data map[string]string) error
}

type PartnerEventDispatcher interface {
	Dispatcher
	EmitPartnerEvent(ctx context.Context, recipientUserID string, event PartnerPushEvent) error
}

type NoopDispatcher struct{}

func (NoopDispatcher) NotifyUser(context.Context, string, string, string, map[string]string) error {
	return nil
}

func (NoopDispatcher) EmitPartnerEvent(context.Context, string, PartnerPushEvent) error {
	return nil
}

type Handler struct {
	store TokenStore
	now   func() time.Time
}

func NewHandler(store TokenStore, now func() time.Time) *Handler {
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

	if platform == "android" && (provider == "fcm" || provider == "") {
		provider = "jpush"
	}
	if platform == "ios" && env == "" {
		env = "sandbox"
	}
	if platform == "android" && env == "" {
		env = "production"
	}

	validPlatformProvider := (platform == "ios" && provider == "apns") ||
		(platform == "android" && (provider == "jpush" || provider == "fcm"))
	if !validPlatformProvider || token == "" {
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
		CreatedAt:   now,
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
