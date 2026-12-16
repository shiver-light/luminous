package auth

import (
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/middleware"
)

type Handler struct {
	store           Store
	tokens          *TokenManager
	refreshTokenTTL time.Duration
	challengeTTL    time.Duration
	now             func() time.Time
}

func NewHandler(
	store Store,
	tokens *TokenManager,
	refreshTokenTTL time.Duration,
	challengeTTL time.Duration,
	now func() time.Time,
) *Handler {
	if now == nil {
		now = func() time.Time { return time.Now().UTC() }
	}
	if refreshTokenTTL <= 0 {
		refreshTokenTTL = 30 * 24 * time.Hour
	}
	if challengeTTL <= 0 {
		challengeTTL = 5 * time.Minute
	}
	return &Handler{
		store:           store,
		tokens:          tokens,
		refreshTokenTTL: refreshTokenTTL,
		challengeTTL:    challengeTTL,
		now:             now,
	}
}

type registerRequest struct {
	Platform        string `json:"platform"`
	DeviceName      string `json:"deviceName"`
	DevicePublicKey string `json:"devicePublicKey"`
}

func (h *Handler) Register(c *gin.Context) {
	var req registerRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"code":      10400,
			"message":   "invalid_request_body",
			"requestId": middleware.GetRequestID(c),
		})
		return
	}

	platform := strings.ToLower(strings.TrimSpace(req.Platform))
	if platform != "ios" && platform != "android" {
		c.JSON(http.StatusBadRequest, gin.H{
			"code":      10400,
			"message":   "unsupported_platform",
			"requestId": middleware.GetRequestID(c),
		})
		return
	}

	if _, err := ValidateP256PublicKeyBase64(req.DevicePublicKey); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"code":      10400,
			"message":   "invalid_device_public_key",
			"requestId": middleware.GetRequestID(c),
		})
		return
	}

	now := h.now().UTC()
	userID, err := NewUUIDv4()
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "internal_error", "requestId": middleware.GetRequestID(c)})
		return
	}
	deviceID, err := NewUUIDv4()
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "internal_error", "requestId": middleware.GetRequestID(c)})
		return
	}
	sessionID, err := NewUUIDv4()
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "internal_error", "requestId": middleware.GetRequestID(c)})
		return
	}
	refreshToken, err := GenerateRandomToken(32)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "internal_error", "requestId": middleware.GetRequestID(c)})
		return
	}

	user := UserRecord{
		ID:        userID,
		Status:    "active",
		CreatedAt: now,
		UpdatedAt: now,
	}
	device := DeviceRecord{
		ID:         deviceID,
		UserID:     userID,
		Platform:   platform,
		DeviceName: strings.TrimSpace(req.DeviceName),
		PublicKey:  strings.TrimSpace(req.DevicePublicKey),
		CreatedAt:  now,
		LastSeenAt: now,
	}
	session := SessionRecord{
		ID:               sessionID,
		UserID:           userID,
		DeviceID:         deviceID,
		RefreshTokenHash: HashToken(refreshToken),
		ExpiresAt:        now.Add(h.refreshTokenTTL),
		CreatedAt:        now,
		LastUsedAt:       now,
	}

	if err := h.store.CreateAnonymousUserAndDevice(c.Request.Context(), user, device, session); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "registration_failed", "requestId": middleware.GetRequestID(c)})
		return
	}

	accessToken, accessExp, err := h.tokens.IssueAccessToken(userID, deviceID, sessionID)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "token_issue_failed", "requestId": middleware.GetRequestID(c)})
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"code": 0,
		"data": gin.H{
			"userId":       userID,
			"deviceId":     deviceID,
			"accessToken":  accessToken,
			"refreshToken": refreshToken,
			"expiresAt":    accessExp.Format(time.RFC3339),
		},
		"requestId": middleware.GetRequestID(c),
	})
}

type challengeRequest struct {
	DeviceID string `json:"deviceId"`
}

func (h *Handler) Challenge(c *gin.Context) {
	var req challengeRequest
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.DeviceID) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_device_id", "requestId": middleware.GetRequestID(c)})
		return
	}
	deviceID := strings.TrimSpace(req.DeviceID)
	if _, err := h.store.GetDevice(c.Request.Context(), deviceID); err != nil {
		if errors.Is(err, ErrDeviceNotFound) {
			c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "device_not_found", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "internal_error", "requestId": middleware.GetRequestID(c)})
		return
	}

	challengeID, err := NewUUIDv4()
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "internal_error", "requestId": middleware.GetRequestID(c)})
		return
	}
	nonce, err := GenerateRandomHex(24)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "internal_error", "requestId": middleware.GetRequestID(c)})
		return
	}

	now := h.now().UTC()
	exp := now.Add(h.challengeTTL)
	if err := h.store.CreateChallenge(c.Request.Context(), ChallengeRecord{
		ID:        challengeID,
		DeviceID:  deviceID,
		Nonce:     nonce,
		ExpiresAt: exp,
		CreatedAt: now,
	}); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "challenge_create_failed", "requestId": middleware.GetRequestID(c)})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"code": 0,
		"data": gin.H{
			"challengeId": challengeID,
			"nonce":       nonce,
			"expiresAt":   exp.Format(time.RFC3339),
		},
		"requestId": middleware.GetRequestID(c),
	})
}

type verifyRequest struct {
	DeviceID    string `json:"deviceId"`
	ChallengeID string `json:"challengeId"`
	Nonce       string `json:"nonce"`
	Signature   string `json:"signature"`
}

func (h *Handler) Verify(c *gin.Context) {
	var req verifyRequest
	if err := c.ShouldBindJSON(&req); err != nil ||
		strings.TrimSpace(req.DeviceID) == "" ||
		strings.TrimSpace(req.ChallengeID) == "" ||
		strings.TrimSpace(req.Nonce) == "" ||
		strings.TrimSpace(req.Signature) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_verify_request", "requestId": middleware.GetRequestID(c)})
		return
	}

	dev, err := h.store.GetDevice(c.Request.Context(), strings.TrimSpace(req.DeviceID))
	if err != nil {
		if errors.Is(err, ErrDeviceNotFound) {
			c.JSON(http.StatusUnauthorized, gin.H{"code": 10401, "message": "invalid_credentials", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "internal_error", "requestId": middleware.GetRequestID(c)})
		return
	}

	if err := VerifyP256Signature(dev.PublicKey, strings.TrimSpace(req.Nonce), req.Signature); err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"code": 10401, "message": "invalid_signature", "requestId": middleware.GetRequestID(c)})
		return
	}

	now := h.now().UTC()
	sessionID, err := NewUUIDv4()
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "internal_error", "requestId": middleware.GetRequestID(c)})
		return
	}
	refreshToken, err := GenerateRandomToken(32)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "internal_error", "requestId": middleware.GetRequestID(c)})
		return
	}

	sess := SessionRecord{
		ID:               sessionID,
		UserID:           dev.UserID,
		DeviceID:         dev.ID,
		RefreshTokenHash: HashToken(refreshToken),
		ExpiresAt:        now.Add(h.refreshTokenTTL),
		CreatedAt:        now,
		LastUsedAt:       now,
	}

	if _, err := h.store.ConsumeChallengeAndCreateSession(c.Request.Context(), dev.ID, strings.TrimSpace(req.ChallengeID), now, sess); err != nil {
		if errors.Is(err, ErrChallengeInvalid) || errors.Is(err, ErrDeviceNotFound) {
			c.JSON(http.StatusUnauthorized, gin.H{"code": 10401, "message": "challenge_invalid_or_expired", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "internal_error", "requestId": middleware.GetRequestID(c)})
		return
	}

	accessToken, accessExp, err := h.tokens.IssueAccessToken(dev.UserID, dev.ID, sessionID)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "token_issue_failed", "requestId": middleware.GetRequestID(c)})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"code": 0,
		"data": gin.H{
			"userId":       dev.UserID,
			"deviceId":     dev.ID,
			"accessToken":  accessToken,
			"refreshToken": refreshToken,
			"expiresAt":    accessExp.Format(time.RFC3339),
		},
		"requestId": middleware.GetRequestID(c),
	})
}

type refreshRequest struct {
	RefreshToken string `json:"refreshToken"`
}

func (h *Handler) Refresh(c *gin.Context) {
	var req refreshRequest
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.RefreshToken) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_refresh_token", "requestId": middleware.GetRequestID(c)})
		return
	}

	now := h.now().UTC()
	newRefreshToken, err := GenerateRandomToken(32)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "internal_error", "requestId": middleware.GetRequestID(c)})
		return
	}

	sess, err := h.store.RotateRefreshSession(
		c.Request.Context(),
		HashToken(strings.TrimSpace(req.RefreshToken)),
		HashToken(newRefreshToken),
		now,
		now.Add(h.refreshTokenTTL),
	)
	if err != nil {
		if errors.Is(err, ErrSessionInvalid) {
			c.JSON(http.StatusUnauthorized, gin.H{"code": 10401, "message": "refresh_session_invalid", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "internal_error", "requestId": middleware.GetRequestID(c)})
		return
	}

	accessToken, accessExp, err := h.tokens.IssueAccessToken(sess.UserID, sess.DeviceID, sess.ID)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "token_issue_failed", "requestId": middleware.GetRequestID(c)})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"code": 0,
		"data": gin.H{
			"userId":       sess.UserID,
			"deviceId":     sess.DeviceID,
			"accessToken":  accessToken,
			"refreshToken": newRefreshToken,
			"expiresAt":    accessExp.Format(time.RFC3339),
		},
		"requestId": middleware.GetRequestID(c),
	})
}

func (h *Handler) Logout(c *gin.Context) {
	sessionID := middleware.GetAuthSessionID(c)
	if sessionID == "" {
		c.JSON(http.StatusUnauthorized, gin.H{"code": 10401, "message": "unauthorized", "requestId": middleware.GetRequestID(c)})
		return
	}
	if err := h.store.RevokeSession(c.Request.Context(), sessionID, h.now().UTC()); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "logout_failed", "requestId": middleware.GetRequestID(c)})
		return
	}
	c.JSON(http.StatusOK, gin.H{
		"code":      0,
		"data":      gin.H{"revoked": true},
		"requestId": middleware.GetRequestID(c),
	})
}

func (h *Handler) Me(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	deviceID := middleware.GetAuthDeviceID(c)
	dev, err := h.store.GetDevice(c.Request.Context(), deviceID)
	if err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"code": 10401, "message": "device_not_found", "requestId": middleware.GetRequestID(c)})
		return
	}
	c.JSON(http.StatusOK, gin.H{
		"code": 0,
		"data": gin.H{
			"userId":   userID,
			"deviceId": deviceID,
			"platform": dev.Platform,
		},
		"requestId": middleware.GetRequestID(c),
	})
}
