package album

import (
	"errors"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/middleware"
	"github.com/luminous-photo/luminous/server/internal/push"
)

type Handler struct {
	store      Store
	dispatcher push.Dispatcher
	now        func() time.Time
}

func NewHandler(store Store, dispatcher push.Dispatcher, now func() time.Time) *Handler {
	if dispatcher == nil {
		dispatcher = push.NoopDispatcher{}
	}
	if now == nil {
		now = func() time.Time { return time.Now().UTC() }
	}
	return &Handler{store: store, dispatcher: dispatcher, now: now}
}

type upsertArtworkRequest struct {
	SessionID     string  `json:"sessionId"`
	Title         string  `json:"title"`
	CaptureFormat string  `json:"captureFormat"`
	FilmStockID   string  `json:"filmStockId"`
	ChromaHex     string  `json:"chromaHex"`
	LeftPhotoID   *string `json:"leftPhotoId"`
	RightPhotoID  *string `json:"rightPhotoId"`
	ArtworkDate   string  `json:"artworkDate"`
}

func (h *Handler) UpsertArtwork(c *gin.Context) {
	var req upsertArtworkRequest
	if err := c.ShouldBindJSON(&req); err != nil ||
		strings.TrimSpace(req.SessionID) == "" ||
		strings.TrimSpace(req.Title) == "" ||
		len(strings.TrimSpace(req.ArtworkDate)) != 10 {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_artwork_payload", "requestId": middleware.GetRequestID(c)})
		return
	}
	format := strings.TrimSpace(req.CaptureFormat)
	if format == "" {
		format = "single"
	}

	rec, err := h.store.UpsertArtwork(c.Request.Context(), UpsertArtworkInput{
		UserID:        middleware.GetAuthUserID(c),
		SessionID:     strings.TrimSpace(req.SessionID),
		Title:         strings.TrimSpace(req.Title),
		CaptureFormat: format,
		FilmStockID:   strings.TrimSpace(req.FilmStockID),
		ChromaHex:     strings.TrimSpace(req.ChromaHex),
		LeftPhotoID:   req.LeftPhotoID,
		RightPhotoID:  req.RightPhotoID,
		ArtworkDate:   strings.TrimSpace(req.ArtworkDate),
		Now:           h.now().UTC(),
	})
	if err != nil {
		if errors.Is(err, ErrSessionInvalid) {
			c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "session_not_found_or_inaccessible", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "artwork_save_failed", "requestId": middleware.GetRequestID(c)})
		return
	}
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": serializeArtwork(rec), "requestId": middleware.GetRequestID(c)})
}

func (h *Handler) Sync(c *gin.Context) {
	var since *time.Time
	if raw := strings.TrimSpace(c.Query("since")); raw != "" {
		parsed, err := time.Parse(time.RFC3339, raw)
		if err != nil {
			c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_since_cursor", "requestId": middleware.GetRequestID(c)})
			return
		}
		u := parsed.UTC()
		since = &u
	}
	limit := 50
	if rawLimit := strings.TrimSpace(c.Query("limit")); rawLimit != "" {
		if n, err := strconv.Atoi(rawLimit); err == nil && n > 0 {
			limit = n
		}
	}

	rows, hasMore, err := h.store.SyncArtworks(c.Request.Context(), middleware.GetAuthUserID(c), since, limit)
	if err != nil {
		if errors.Is(err, ErrNoActivePairing) {
			c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "no_active_pairing", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "album_sync_failed", "requestId": middleware.GetRequestID(c)})
		return
	}

	items := make([]gin.H, 0, len(rows))
	var nextCursor any
	for _, r := range rows {
		items = append(items, serializeArtwork(r))
	}
	if len(rows) > 0 {
		nextCursor = rows[len(rows)-1].UpdatedAt.UTC().Format(time.RFC3339)
	}
	c.JSON(http.StatusOK, gin.H{
		"code": 0,
		"data": gin.H{
			"items":      items,
			"hasMore":    hasMore,
			"nextCursor": nextCursor,
		},
		"requestId": middleware.GetRequestID(c),
	})
}

type addLetterRequest struct {
	Body         string  `json:"body"`
	ReplyPhotoID *string `json:"replyPhotoId"`
}

func (h *Handler) AddLetter(c *gin.Context) {
	var req addLetterRequest
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.Body) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_letter_body", "requestId": middleware.GetRequestID(c)})
		return
	}
	body := strings.TrimSpace(req.Body)
	if len([]rune(body)) > 1000 {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "letter_too_long", "requestId": middleware.GetRequestID(c)})
		return
	}

	rec, partnerID, err := h.store.AddLetter(c.Request.Context(), strings.TrimSpace(c.Param("id")), middleware.GetAuthUserID(c), body, req.ReplyPhotoID, h.now().UTC())
	if err != nil {
		if errors.Is(err, ErrArtworkNotFound) {
			c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "artwork_not_found", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "letter_create_failed", "requestId": middleware.GetRequestID(c)})
		return
	}
	if partnerID != "" {
		now := h.now().UTC()
		if pd, ok := h.dispatcher.(push.PartnerEventDispatcher); ok {
			ev := push.NewPartnerEvent(push.EventReplyReceived, rec.PairingID, "", 0, now.Format("2006-01-02"), "", rec.ArtworkID, now)
			_ = pd.EmitPartnerEvent(c.Request.Context(), partnerID, ev)
		} else {
			_ = h.dispatcher.NotifyUser(c.Request.Context(), partnerID, push.DefaultNotificationTitle, "收到一封新的摄影回信。", map[string]string{
				"eventType": push.EventReplyReceived,
				"artworkId": rec.ArtworkID,
				"letterId":  rec.ID,
			})
		}
	}
	c.JSON(http.StatusCreated, gin.H{"code": 0, "data": serializeLetter(rec), "requestId": middleware.GetRequestID(c)})
}

func (h *Handler) ListLetters(c *gin.Context) {
	rows, err := h.store.ListLetters(c.Request.Context(), strings.TrimSpace(c.Param("id")), middleware.GetAuthUserID(c))
	if err != nil {
		if errors.Is(err, ErrArtworkNotFound) {
			c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "artwork_not_found", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "letters_list_failed", "requestId": middleware.GetRequestID(c)})
		return
	}
	items := make([]gin.H, 0, len(rows))
	for _, r := range rows {
		items = append(items, serializeLetter(r))
	}
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": items, "requestId": middleware.GetRequestID(c)})
}

func serializeArtwork(rec SharedArtworkRecord) gin.H {
	return gin.H{
		"artworkId":     rec.ID,
		"pairingId":     rec.PairingID,
		"sessionId":     rec.SessionID,
		"title":         rec.Title,
		"captureFormat": rec.CaptureFormat,
		"filmStockId":   rec.FilmStockID,
		"chromaHex":     rec.ChromaHex,
		"leftPhotoId":   rec.LeftPhotoID,
		"rightPhotoId":  rec.RightPhotoID,
		"artworkDate":   rec.ArtworkDate,
		"createdAt":     rec.CreatedAt.UTC().Format(time.RFC3339),
		"updatedAt":     rec.UpdatedAt.UTC().Format(time.RFC3339),
	}
}

func serializeLetter(rec PhotoLetterRecord) gin.H {
	return gin.H{
		"letterId":     rec.ID,
		"artworkId":    rec.ArtworkID,
		"senderUserId": rec.SenderUserID,
		"body":         rec.Body,
		"replyPhotoId": rec.ReplyPhotoID,
		"createdAt":    rec.CreatedAt.UTC().Format(time.RFC3339),
	}
}
