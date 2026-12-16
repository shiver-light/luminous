package extendedplay

import (
	"errors"
	"net/http"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/middleware"
)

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

type createExchangeReq struct {
	FilmStockID string  `json:"filmStockId"`
	PhotoID     *string `json:"photoId"`
}

func (h *Handler) CreateFilmExchange(c *gin.Context) {
	var req createExchangeReq
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.FilmStockID) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_film_exchange_payload", "requestId": middleware.GetRequestID(c)})
		return
	}
	now := h.now().UTC()
	rec, err := h.store.CreateFilmExchange(c.Request.Context(), middleware.GetAuthUserID(c), strings.TrimSpace(req.FilmStockID), req.PhotoID, now, now.Add(48*time.Hour))
	if err != nil {
		handlePlayError(c, err)
		return
	}
	c.JSON(http.StatusCreated, gin.H{"code": 0, "data": serializeExchange(rec), "requestId": middleware.GetRequestID(c)})
}

type acceptExchangeReq struct {
	PhotoID *string `json:"photoId"`
}

func (h *Handler) AcceptFilmExchange(c *gin.Context) {
	var req acceptExchangeReq
	_ = c.ShouldBindJSON(&req)
	rec, err := h.store.AcceptFilmExchange(c.Request.Context(), c.Param("id"), middleware.GetAuthUserID(c), req.PhotoID, h.now().UTC())
	if err != nil {
		handlePlayError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": serializeExchange(rec), "requestId": middleware.GetRequestID(c)})
}

type createMomentReq struct {
	PromptTitle   string `json:"promptTitle"`
	WindowSeconds int64  `json:"windowSeconds"`
}

func (h *Handler) CreateSameMoment(c *gin.Context) {
	var req createMomentReq
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.PromptTitle) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_same_moment_payload", "requestId": middleware.GetRequestID(c)})
		return
	}
	sec := req.WindowSeconds
	if sec <= 0 || sec > 3600 {
		sec = 900
	}
	now := h.now().UTC()
	rec, err := h.store.CreateSameMoment(c.Request.Context(), middleware.GetAuthUserID(c), strings.TrimSpace(req.PromptTitle), now, now.Add(time.Duration(sec)*time.Second))
	if err != nil {
		handlePlayError(c, err)
		return
	}
	c.JSON(http.StatusCreated, gin.H{"code": 0, "data": serializeMoment(rec), "requestId": middleware.GetRequestID(c)})
}

func (h *Handler) RespondSameMoment(c *gin.Context) {
	rec, err := h.store.RespondSameMoment(c.Request.Context(), c.Param("id"), middleware.GetAuthUserID(c), h.now().UTC())
	if err != nil {
		handlePlayError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": serializeMoment(rec), "requestId": middleware.GetRequestID(c)})
}

type createPaperBoxReq struct {
	PaperID    string `json:"paperId"`
	TotalCount int    `json:"totalCount"`
}

func (h *Handler) CreatePaperBox(c *gin.Context) {
	var req createPaperBoxReq
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.PaperID) == "" || req.TotalCount <= 0 || req.TotalCount > 50 {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_paper_box_payload", "requestId": middleware.GetRequestID(c)})
		return
	}
	rec, err := h.store.CreatePaperBox(c.Request.Context(), middleware.GetAuthUserID(c), strings.TrimSpace(req.PaperID), req.TotalCount, h.now().UTC())
	if err != nil {
		handlePlayError(c, err)
		return
	}
	c.JSON(http.StatusCreated, gin.H{"code": 0, "data": serializePaperBox(rec), "requestId": middleware.GetRequestID(c)})
}

func (h *Handler) DrawPaperSheet(c *gin.Context) {
	rec, err := h.store.DrawPaperSheet(c.Request.Context(), c.Param("id"), middleware.GetAuthUserID(c), h.now().UTC())
	if err != nil {
		handlePlayError(c, err)
		return
	}
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": serializePaperBox(rec), "requestId": middleware.GetRequestID(c)})
}

type createDelayedLetterReq struct {
	Body      string  `json:"body"`
	PhotoID   *string `json:"photoId"`
	DeliverAt string  `json:"deliverAt"`
}

func (h *Handler) CreateDelayedLetter(c *gin.Context) {
	var req createDelayedLetterReq
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.Body) == "" || strings.TrimSpace(req.DeliverAt) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_delayed_letter_payload", "requestId": middleware.GetRequestID(c)})
		return
	}
	deliverAt, err := time.Parse(time.RFC3339, strings.TrimSpace(req.DeliverAt))
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_deliver_at", "requestId": middleware.GetRequestID(c)})
		return
	}
	now := h.now().UTC()
	rec, err := h.store.CreateDelayedLetter(c.Request.Context(), middleware.GetAuthUserID(c), strings.TrimSpace(req.Body), req.PhotoID, deliverAt.UTC(), now)
	if err != nil {
		handlePlayError(c, err)
		return
	}
	c.JSON(http.StatusCreated, gin.H{"code": 0, "data": serializeDelayedLetter(rec, middleware.GetAuthUserID(c), now), "requestId": middleware.GetRequestID(c)})
}

func (h *Handler) ListDelayedLetters(c *gin.Context) {
	now := h.now().UTC()
	userID := middleware.GetAuthUserID(c)
	rows, err := h.store.ListDelayedLetters(c.Request.Context(), userID)
	if err != nil {
		handlePlayError(c, err)
		return
	}
	items := make([]gin.H, 0, len(rows))
	for _, r := range rows {
		items = append(items, serializeDelayedLetter(r, userID, now))
	}
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": items, "requestId": middleware.GetRequestID(c)})
}

func handlePlayError(c *gin.Context, err error) {
	switch {
	case errors.Is(err, ErrNoActivePairing):
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "no_active_pairing", "requestId": middleware.GetRequestID(c)})
	case errors.Is(err, ErrNotFound):
		c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "not_found", "requestId": middleware.GetRequestID(c)})
	case errors.Is(err, ErrConflict), errors.Is(err, ErrEmptyPaperBox):
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": err.Error(), "requestId": middleware.GetRequestID(c)})
	default:
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "internal_error", "requestId": middleware.GetRequestID(c)})
	}
}

func serializeExchange(rec FilmExchangeRecord) gin.H {
	return gin.H{
		"exchangeId":       rec.ID,
		"pairingId":        rec.PairingID,
		"initiatorUserId":  rec.InitiatorUserID,
		"recipientUserId":  rec.RecipientUserID,
		"initiatorPhotoId": rec.InitiatorPhotoID,
		"recipientPhotoId": rec.RecipientPhotoID,
		"filmStockId":      rec.FilmStockID,
		"status":           rec.Status,
		"expiresAt":        rec.ExpiresAt.UTC().Format(time.RFC3339),
	}
}

func serializeMoment(rec SameMomentRecord) gin.H {
	return gin.H{
		"momentId":    rec.ID,
		"pairingId":   rec.PairingID,
		"promptTitle": rec.PromptTitle,
		"status":      rec.Status,
		"expiresAt":   rec.ExpiresAt.UTC().Format(time.RFC3339),
	}
}

func serializePaperBox(rec PaperBoxRecord) gin.H {
	return gin.H{
		"boxId":          rec.ID,
		"pairingId":      rec.PairingID,
		"paperId":        rec.PaperID,
		"totalCount":     rec.TotalCount,
		"remainingCount": rec.RemainingCount,
	}
}

func serializeDelayedLetter(rec DelayedLetterRecord, currentUserID string, now time.Time) gin.H {
	delivered := !rec.DeliverAt.After(now)
	status := "sealed"
	var body any = nil
	var photoID any = nil
	if delivered || rec.SenderUserID == currentUserID {
		if delivered {
			status = "delivered"
		}
		body = rec.Body
		photoID = rec.PhotoID
	}
	return gin.H{
		"letterId":        rec.ID,
		"senderUserId":    rec.SenderUserID,
		"recipientUserId": rec.RecipientUserID,
		"status":          status,
		"body":            body,
		"photoId":         photoID,
		"deliverAt":       rec.DeliverAt.UTC().Format(time.RFC3339),
	}
}
