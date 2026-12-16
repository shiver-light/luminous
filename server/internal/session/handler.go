package session

import (
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/middleware"
)

type Handler struct {
	store    Store
	now      func() time.Time
	Together *TogetherHandler
}

func NewHandler(store Store, now func() time.Time) *Handler {
	if now == nil {
		now = func() time.Time { return time.Now().UTC() }
	}
	return &Handler{store: store, now: now}
}

func (h *Handler) Current(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	date := strings.TrimSpace(c.Query("date"))
	if date != "" && !isValidDateKey(date) {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_date_format", "requestId": middleware.GetRequestID(c)})
		return
	}

	rec, err := h.store.GetCurrentForUser(c.Request.Context(), userID, date, h.now().UTC())
	if err != nil {
		if errors.Is(err, ErrNoActivePairing) {
			c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "no_active_pairing", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "session_query_failed", "requestId": middleware.GetRequestID(c)})
		return
	}
	if rec == nil {
		c.JSON(http.StatusOK, gin.H{"code": 0, "data": nil, "requestId": middleware.GetRequestID(c)})
		return
	}
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": serializeSession(*rec), "requestId": middleware.GetRequestID(c)})
}

type createRequest struct {
	SessionDate   string `json:"sessionDate"`
	Timezone      string `json:"timezone"`
	PromptID      string `json:"promptId"`
	PromptTitle   string `json:"promptTitle"`
	PromptType    string `json:"promptType"`
	CaptureFormat string `json:"captureFormat"`
	SharedSeed    *int64 `json:"sharedSeed"`
}

func (h *Handler) Create(c *gin.Context) {
	var req createRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_request_body", "requestId": middleware.GetRequestID(c)})
		return
	}

	sessionDate := strings.TrimSpace(req.SessionDate)
	if !isValidDateKey(sessionDate) {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_session_date", "requestId": middleware.GetRequestID(c)})
		return
	}
	tz := strings.TrimSpace(req.Timezone)
	if tz == "" {
		tz = "UTC"
	}
	if _, err := time.LoadLocation(tz); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_timezone", "requestId": middleware.GetRequestID(c)})
		return
	}

	format := strings.TrimSpace(req.CaptureFormat)
	if format == "" {
		format = "single"
	}
	switch format {
	case "single", "halfFrame", "doubleExposure":
	default:
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_capture_format", "requestId": middleware.GetRequestID(c)})
		return
	}

	if strings.TrimSpace(req.PromptID) == "" || strings.TrimSpace(req.PromptTitle) == "" || strings.TrimSpace(req.PromptType) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_prompt_fields", "requestId": middleware.GetRequestID(c)})
		return
	}

	now := h.now().UTC()
	rec, err := h.store.Create(c.Request.Context(), CreateSessionInput{
		UserID:        middleware.GetAuthUserID(c),
		SessionDate:   sessionDate,
		Timezone:      tz,
		PromptID:      strings.TrimSpace(req.PromptID),
		PromptTitle:   strings.TrimSpace(req.PromptTitle),
		PromptType:    strings.TrimSpace(req.PromptType),
		CaptureFormat: format,
		SharedSeed:    req.SharedSeed,
		Now:           now,
		ExpiresAt:     now.Add(48 * time.Hour),
	})
	if err != nil {
		switch {
		case errors.Is(err, ErrNoActivePairing):
			c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "no_active_pairing", "requestId": middleware.GetRequestID(c)})
		case errors.Is(err, ErrSessionAlreadyExists):
			c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "session_already_exists", "requestId": middleware.GetRequestID(c)})
		default:
			c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "session_create_failed", "requestId": middleware.GetRequestID(c)})
		}
		return
	}
	c.JSON(http.StatusCreated, gin.H{"code": 0, "data": serializeSession(rec), "requestId": middleware.GetRequestID(c)})
}

type joinRequest struct {
	Timezone string `json:"timezone"`
}

func (h *Handler) Join(c *gin.Context) {
	var req joinRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_request_body", "requestId": middleware.GetRequestID(c)})
		return
	}
	tz := strings.TrimSpace(req.Timezone)
	if tz == "" {
		tz = "UTC"
	}
	if _, err := time.LoadLocation(tz); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_timezone", "requestId": middleware.GetRequestID(c)})
		return
	}

	rec, err := h.store.Join(c.Request.Context(), c.Param("id"), middleware.GetAuthUserID(c), tz, h.now().UTC())
	if err != nil {
		handleSessionMutationError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": serializeSession(rec), "requestId": middleware.GetRequestID(c)})
}

type shootRequest struct {
	LocalDate string `json:"localDate"`
}

func (h *Handler) Shoot(c *gin.Context) {
	var req shootRequest
	if err := c.ShouldBindJSON(&req); err != nil || !isValidDateKey(strings.TrimSpace(req.LocalDate)) {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_local_date", "requestId": middleware.GetRequestID(c)})
		return
	}
	rec, err := h.store.RecordShot(c.Request.Context(), c.Param("id"), middleware.GetAuthUserID(c), strings.TrimSpace(req.LocalDate), h.now().UTC())
	if err != nil {
		handleSessionMutationError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": serializeSession(rec), "requestId": middleware.GetRequestID(c)})
}

func handleSessionMutationError(c *gin.Context, err error) {
	switch {
	case errors.Is(err, ErrSessionNotFound):
		c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "session_not_found", "requestId": middleware.GetRequestID(c)})
	case errors.Is(err, ErrSessionExpired):
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "session_expired", "requestId": middleware.GetRequestID(c)})
	case errors.Is(err, ErrInvalidTransition), errors.Is(err, ErrAlreadyShot), errors.Is(err, ErrDateMismatch):
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": err.Error(), "requestId": middleware.GetRequestID(c)})
	default:
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "session_update_failed", "requestId": middleware.GetRequestID(c)})
	}
}

func isValidDateKey(value string) bool {
	if len(value) != 10 {
		return false
	}
	_, err := time.Parse("2006-01-02", value)
	return err == nil
}

func serializeSession(rec SharedSessionRecord) gin.H {
	var userAShotAt any
	if rec.UserAShotAt != nil {
		userAShotAt = rec.UserAShotAt.UTC().Format(time.RFC3339)
	}
	var userBShotAt any
	if rec.UserBShotAt != nil {
		userBShotAt = rec.UserBShotAt.UTC().Format(time.RFC3339)
	}
	var completedAt any
	if rec.CompletedAt != nil {
		completedAt = rec.CompletedAt.UTC().Format(time.RFC3339)
	}
	return gin.H{
		"sessionId":         rec.ID,
		"pairingId":         rec.PairingID,
		"sessionDate":       rec.SessionDate,
		"initiatorUserId":   rec.InitiatorUserID,
		"initiatorTimezone": rec.InitiatorTimezone,
		"partnerTimezone":   rec.PartnerTimezone,
		"sharedSeed":        rec.SharedSeed,
		"promptId":          rec.PromptID,
		"promptTitle":       rec.PromptTitle,
		"promptType":        rec.PromptType,
		"captureFormat":     rec.CaptureFormat,
		"status":            rec.Status,
		"userAShotAt":       userAShotAt,
		"userBShotAt":       userBShotAt,
		"expiresAt":         rec.ExpiresAt.UTC().Format(time.RFC3339),
		"completedAt":       completedAt,
	}
}
