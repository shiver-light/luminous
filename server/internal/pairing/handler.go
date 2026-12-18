package pairing

import (
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/middleware"
	"github.com/luminous-photo/luminous/server/internal/push"
)

type Handler struct {
	store      Store
	inviteTTL  time.Duration
	now        func() time.Time
	dispatcher push.PartnerEventDispatcher
}

func NewHandler(store Store, inviteTTL time.Duration, now func() time.Time) *Handler {
	if now == nil {
		now = func() time.Time { return time.Now().UTC() }
	}
	if inviteTTL <= 0 {
		inviteTTL = 24 * time.Hour
	}
	return &Handler{
		store:      store,
		inviteTTL:  inviteTTL,
		now:        now,
		dispatcher: push.NoopDispatcher{},
	}
}

func (h *Handler) SetDispatcher(d push.PartnerEventDispatcher) {
	if d == nil {
		h.dispatcher = push.NoopDispatcher{}
		return
	}
	h.dispatcher = d
}

func (h *Handler) Status(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	rec, err := h.store.GetCurrentForUser(c.Request.Context(), userID, h.now().UTC())
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "pairing_query_failed", "requestId": middleware.GetRequestID(c)})
		return
	}
	if rec == nil {
		c.JSON(http.StatusOK, gin.H{
			"code": 0,
			"data": gin.H{
				"status": "none",
			},
			"requestId": middleware.GetRequestID(c),
		})
		return
	}
	payload := serializePairing(*rec, userID)
	if rec.Status == "active" {
		if partnerID, ok := payload["partnerUserId"].(string); ok && partnerID != "" {
			if gs, ok := h.store.(*GormStore); ok {
				if profile, err := gs.GetPartnerProfile(c.Request.Context(), partnerID); err == nil && profile != nil {
					payload["partnerProfile"] = profile
				}
			}
		}
	}
	c.JSON(http.StatusOK, gin.H{
		"code":      0,
		"data":      payload,
		"requestId": middleware.GetRequestID(c),
	})
}

func (h *Handler) CreateInvite(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	now := h.now().UTC()
	rec, err := h.store.CreateInvite(c.Request.Context(), userID, now, now.Add(h.inviteTTL))
	if err != nil {
		if errors.Is(err, ErrAlreadyPaired) {
			c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "already_paired", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "invite_create_failed", "requestId": middleware.GetRequestID(c)})
		return
	}
	c.JSON(http.StatusCreated, gin.H{
		"code":      0,
		"data":      serializePairing(rec, userID),
		"requestId": middleware.GetRequestID(c),
	})
}

type joinRequest struct {
	InviteCode string `json:"inviteCode"`
}

func (h *Handler) Join(c *gin.Context) {
	var req joinRequest
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.InviteCode) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_invite_code", "requestId": middleware.GetRequestID(c)})
		return
	}

	userID := middleware.GetAuthUserID(c)
	now := h.now().UTC()
	rec, err := h.store.JoinInvite(c.Request.Context(), userID, req.InviteCode, now)
	if err != nil {
		switch {
		case errors.Is(err, ErrAlreadyPaired):
			c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "already_paired", "requestId": middleware.GetRequestID(c)})
		case errors.Is(err, ErrInviteNotFound):
			c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "invite_not_found_or_expired", "requestId": middleware.GetRequestID(c)})
		case errors.Is(err, ErrCannotJoinSelf):
			c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "cannot_join_own_invite", "requestId": middleware.GetRequestID(c)})
		default:
			c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "pairing_join_failed", "requestId": middleware.GetRequestID(c)})
		}
		return
	}
	if partnerID := partnerOf(rec, userID); partnerID != "" && h.dispatcher != nil {
		ev := push.NewPartnerEvent(push.EventPairingEstablished, rec.ID, "", 0, now.Format("2006-01-02"), "", "", now)
		_ = h.dispatcher.EmitPartnerEvent(c.Request.Context(), partnerID, ev)
	}
	c.JSON(http.StatusOK, gin.H{
		"code":      0,
		"data":      serializePairing(rec, userID),
		"requestId": middleware.GetRequestID(c),
	})
}

func (h *Handler) Dissolve(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	now := h.now().UTC()
	rec, err := h.store.DissolveForUser(c.Request.Context(), userID, now)
	if err != nil {
		if errors.Is(err, ErrNoActivePairing) {
			c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "no_active_pairing", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "pairing_dissolve_failed", "requestId": middleware.GetRequestID(c)})
		return
	}
	if partnerID := partnerOf(rec, userID); partnerID != "" && h.dispatcher != nil {
		ev := push.NewPartnerEvent(push.EventPairingDissolved, rec.ID, "", 0, now.Format("2006-01-02"), "", "", now)
		_ = h.dispatcher.EmitPartnerEvent(c.Request.Context(), partnerID, ev)
	}
	c.JSON(http.StatusOK, gin.H{
		"code":      0,
		"data":      serializePairing(rec, userID),
		"requestId": middleware.GetRequestID(c),
	})
}

func partnerOf(rec PairingRecord, currentUserID string) string {
	if rec.UserAID == currentUserID && rec.UserBID != nil {
		return *rec.UserBID
	}
	if rec.UserBID != nil && *rec.UserBID == currentUserID {
		return rec.UserAID
	}
	return ""
}

func serializePairing(rec PairingRecord, currentUserID string) gin.H {
	var partnerUserID any = nil
	if rec.Status == "active" {
		if rec.UserAID == currentUserID && rec.UserBID != nil {
			partnerUserID = *rec.UserBID
		} else if rec.UserBID != nil && *rec.UserBID == currentUserID {
			partnerUserID = rec.UserAID
		}
	}
	var pairedAt any = nil
	if rec.PairedAt != nil {
		pairedAt = rec.PairedAt.UTC().Format(time.RFC3339)
	}
	return gin.H{
		"pairingId":     rec.ID,
		"status":        rec.Status,
		"inviteCode":    rec.InviteCode,
		"qrPayload":     "luminous://pair?code=" + rec.InviteCode,
		"partnerUserId": partnerUserID,
		"expiresAt":     rec.ExpiresAt.UTC().Format(time.RFC3339),
		"pairedAt":      pairedAt,
	}
}
