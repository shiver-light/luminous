package photosync

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"io"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/middleware"
	"github.com/luminous-photo/luminous/server/internal/push"
	"github.com/luminous-photo/luminous/server/internal/storage"
)

type SessionMetaLookup func(ctx context.Context, sessionID string) (captureFormat, sessionDate string, revision int64, ok bool)

type Handler struct {
	store         Store
	blobStore     storage.Storage
	maxFileSize   int64
	photoTTL      time.Duration
	now           func() time.Time
	dispatcher    push.PartnerEventDispatcher
	sessionLookup SessionMetaLookup
}

func NewHandler(store Store, blobStore storage.Storage, maxFileSize int64, now func() time.Time) *Handler {
	if maxFileSize <= 0 {
		maxFileSize = 25 << 20
	}
	if now == nil {
		now = func() time.Time { return time.Now().UTC() }
	}
	return &Handler{
		store:       store,
		blobStore:   blobStore,
		maxFileSize: maxFileSize,
		photoTTL:    30 * 24 * time.Hour,
		now:         now,
		dispatcher:  push.NoopDispatcher{},
	}
}

func (h *Handler) SetDispatcher(d push.PartnerEventDispatcher, lookup SessionMetaLookup) {
	if d == nil {
		h.dispatcher = push.NoopDispatcher{}
	} else {
		h.dispatcher = d
	}
	h.sessionLookup = lookup
}

type ticketRequest struct {
	SessionID string `json:"sessionId"`
}

func (h *Handler) IssueUploadTicket(c *gin.Context) {
	var req ticketRequest
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.SessionID) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_session_id", "requestId": middleware.GetRequestID(c)})
		return
	}
	now := h.now().UTC()
	rec, err := h.store.IssueUploadTicket(c.Request.Context(), strings.TrimSpace(req.SessionID), middleware.GetAuthUserID(c), h.maxFileSize, now, now.Add(15*time.Minute))
	if err != nil {
		if errors.Is(err, ErrSessionNotAccessible) {
			c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "session_not_found_or_inaccessible", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "ticket_issue_failed", "requestId": middleware.GetRequestID(c)})
		return
	}
	c.JSON(http.StatusCreated, gin.H{
		"code": 0,
		"data": gin.H{
			"ticketId":   rec.ID,
			"sessionId":  rec.SessionID,
			"storageKey": rec.StorageKey,
			"maxBytes":   rec.MaxBytes,
			"uploadPath": "/api/v1/photos/upload/" + rec.ID,
			"expiresAt":  rec.ExpiresAt.UTC().Format(time.RFC3339),
		},
		"requestId": middleware.GetRequestID(c),
	})
}

func (h *Handler) UploadEncryptedPhoto(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	ticketID := strings.TrimSpace(c.Param("ticketId"))
	idempotencyKey := strings.TrimSpace(c.GetHeader("X-Idempotency-Key"))
	expectedSHA := strings.ToLower(strings.TrimSpace(c.GetHeader("X-Content-SHA256")))
	nonce := strings.TrimSpace(c.GetHeader("X-Encryption-Nonce"))
	alg := strings.TrimSpace(c.GetHeader("X-Encryption-Alg"))
	if alg == "" {
		alg = "AES-256-GCM"
	}
	if idempotencyKey == "" || len(expectedSHA) != 64 || nonce == "" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "missing_encryption_or_idempotency_headers", "requestId": middleware.GetRequestID(c)})
		return
	}

	var slot *string
	if rawSlot := strings.ToLower(strings.TrimSpace(c.GetHeader("X-Half-Frame-Slot"))); rawSlot != "" {
		if rawSlot != "left" && rawSlot != "right" {
			c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_half_frame_slot", "requestId": middleware.GetRequestID(c)})
			return
		}
		slot = &rawSlot
	}
	var renderMeta *string
	if rawMeta := strings.TrimSpace(c.GetHeader("X-Render-Meta")); rawMeta != "" {
		if len(rawMeta) > 8192 {
			c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "render_meta_too_large", "requestId": middleware.GetRequestID(c)})
			return
		}
		renderMeta = &rawMeta
	}

	now := h.now().UTC()
	if existing, err := h.store.FindByIdempotencyKey(c.Request.Context(), userID, idempotencyKey); err == nil && existing != nil {
		c.JSON(http.StatusOK, gin.H{"code": 0, "data": serializePhoto(*existing, userID, now), "requestId": middleware.GetRequestID(c)})
		return
	}

	ticket, err := h.store.GetTicketForUpload(c.Request.Context(), ticketID, userID, now)
	if err != nil {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "upload_ticket_invalid", "requestId": middleware.GetRequestID(c)})
		return
	}

	limited := io.LimitReader(c.Request.Body, ticket.MaxBytes+1)
	payload, err := io.ReadAll(limited)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "read_body_failed", "requestId": middleware.GetRequestID(c)})
		return
	}
	if int64(len(payload)) == 0 {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "empty_payload", "requestId": middleware.GetRequestID(c)})
		return
	}
	if int64(len(payload)) > ticket.MaxBytes {
		c.JSON(http.StatusRequestEntityTooLarge, gin.H{"code": 10413, "message": "payload_too_large", "requestId": middleware.GetRequestID(c)})
		return
	}

	sum := sha256.Sum256(payload)
	actualSHA := hex.EncodeToString(sum[:])
	if actualSHA != expectedSHA {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "sha256_mismatch", "requestId": middleware.GetRequestID(c)})
		return
	}

	if err := h.blobStore.Put(c.Request.Context(), ticket.StorageKey, bytes.NewReader(payload), int64(len(payload))); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "blob_store_failed", "requestId": middleware.GetRequestID(c)})
		return
	}

	revealAt := now
	if rawRevealAt := strings.TrimSpace(c.GetHeader("X-Reveal-At")); rawRevealAt != "" {
		if parsed, err := time.Parse(time.RFC3339, rawRevealAt); err == nil {
			parsedUTC := parsed.UTC()
			minAllowed := now.Add(-7 * 24 * time.Hour)
			maxAllowed := now.Add(7 * 24 * time.Hour)
			if !parsedUTC.Before(minAllowed) && !parsedUTC.After(maxAllowed) {
				revealAt = parsedUTC
			}
		}
	} else if rawDelay := strings.TrimSpace(c.GetHeader("X-Reveal-Delay-Seconds")); rawDelay != "" {
		baseTime := now
		if rawCapturedAt := strings.TrimSpace(c.GetHeader("X-Captured-At")); rawCapturedAt != "" {
			if captured, err := time.Parse(time.RFC3339, rawCapturedAt); err == nil {
				capturedUTC := captured.UTC()
				if !capturedUTC.Before(now.Add(-7*24*time.Hour)) && !capturedUTC.After(now) {
					baseTime = capturedUTC
				}
			}
		}
		if sec, err := strconv.ParseInt(rawDelay, 10, 64); err == nil && sec > 0 && sec <= 7*24*3600 {
			revealAt = baseTime.Add(time.Duration(sec) * time.Second)
		}
	}

	rec, err := h.store.CompleteUpload(c.Request.Context(), CompleteUploadInput{
		TicketID:        ticket.ID,
		UserID:          userID,
		IdempotencyKey:  idempotencyKey,
		SizeBytes:       int64(len(payload)),
		ContentSHA256:   actualSHA,
		EncryptionAlg:   alg,
		EncryptionNonce: nonce,
		HalfFrameSlot:   slot,
		RenderMeta:      renderMeta,
		RevealAt:        revealAt,
		ExpiresAt:       now.Add(h.photoTTL),
		Now:             now,
	})
	if err != nil {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": err.Error(), "requestId": middleware.GetRequestID(c)})
		return
	}
	h.notifyIfMutualArtworkReady(c.Request.Context(), rec, userID, now)
	c.JSON(http.StatusCreated, gin.H{"code": 0, "data": serializePhoto(rec, userID, now), "requestId": middleware.GetRequestID(c)})
}

func (h *Handler) notifyIfMutualArtworkReady(ctx context.Context, uploaded SharedPhotoRecord, uploaderUserID string, now time.Time) {
	if h.dispatcher == nil || h.sessionLookup == nil {
		return
	}
	rows, err := h.store.ListSessionPhotos(ctx, uploaded.SessionID, uploaderUserID, now)
	if err != nil || len(rows) < 2 {
		return
	}
	partnerID := ""
	hasUploader := false
	for _, r := range rows {
		if r.Status == "developing" {
			return
		}
		if r.UploaderUserID == uploaderUserID {
			hasUploader = true
		} else if r.UploaderUserID != "" {
			partnerID = r.UploaderUserID
		}
	}
	if !hasUploader || partnerID == "" {
		return
	}
	captureFormat, sessionDate, revision, ok := h.sessionLookup(ctx, uploaded.SessionID)
	if !ok {
		return
	}
	eventType := push.EventArtworkReady
	switch captureFormat {
	case "halfFrame":
		eventType = push.EventHalfFrameReady
	case "doubleExposure":
		eventType = push.EventDoubleExposureReady
	}
	ev := push.NewPartnerEvent(eventType, uploaded.PairingID, uploaded.SessionID, revision, sessionDate, "", "", now)
	_ = h.dispatcher.EmitPartnerEvent(ctx, partnerID, ev)
}

func (h *Handler) ListSessionPhotos(c *gin.Context) {
	now := h.now().UTC()
	viewerUserID := middleware.GetAuthUserID(c)
	rows, err := h.store.ListSessionPhotos(c.Request.Context(), strings.TrimSpace(c.Param("id")), viewerUserID, now)
	if err != nil {
		if errors.Is(err, ErrSessionNotAccessible) {
			c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "session_not_found_or_inaccessible", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "list_photos_failed", "requestId": middleware.GetRequestID(c)})
		return
	}
	items := make([]gin.H, 0, len(rows))
	for _, r := range rows {
		items = append(items, serializePhoto(r, viewerUserID, now))
	}
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": items, "requestId": middleware.GetRequestID(c)})
}

func (h *Handler) DownloadPhoto(c *gin.Context) {
	now := h.now().UTC()
	rec, err := h.store.GetPhotoForUser(c.Request.Context(), strings.TrimSpace(c.Param("id")), middleware.GetAuthUserID(c), now)
	if err != nil {
		if errors.Is(err, ErrPhotoNotFound) {
			c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "photo_not_found", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "photo_query_failed", "requestId": middleware.GetRequestID(c)})
		return
	}
	if rec.Status == "developing" {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "developing_not_ready", "requestId": middleware.GetRequestID(c)})
		return
	}
	if rec.Status == "expired" || rec.Status == "deleted" {
		c.JSON(http.StatusGone, gin.H{"code": 10410, "message": "photo_expired", "requestId": middleware.GetRequestID(c)})
		return
	}

	rc, err := h.blobStore.Get(c.Request.Context(), rec.StorageKey)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "blob_not_found", "requestId": middleware.GetRequestID(c)})
		return
	}
	defer func() { _ = rc.Close() }()

	c.Header("X-Content-SHA256", rec.ContentSHA256)
	c.Header("X-Encryption-Alg", rec.EncryptionAlg)
	c.Header("X-Encryption-Nonce", rec.EncryptionNonce)
	c.Header("Content-Type", "application/octet-stream")
	c.Status(http.StatusOK)
	_, _ = io.Copy(c.Writer, rc)
}

func serializePhoto(rec SharedPhotoRecord, viewerUserID string, now time.Time) gin.H {
	effective := rec.Status
	if effective == "" {
		effective = EffectiveStatus(rec, now)
	}
	isPartnerLocked := rec.UploaderUserID != viewerUserID && effective != "revealed"
	if isPartnerLocked {
		return gin.H{
			"photoId":         rec.ID,
			"sessionId":       rec.SessionID,
			"pairingId":       rec.PairingID,
			"uploaderUserId":  rec.UploaderUserID,
			"sizeBytes":       rec.SizeBytes,
			"contentSha256":   "",
			"encryptionAlg":   rec.EncryptionAlg,
			"encryptionNonce": "",
			"halfFrameSlot":   rec.HalfFrameSlot,
			"renderMeta":      nil,
			"status":          effective,
			"downloadAllowed": false,
			"revealAt":        rec.RevealAt.UTC().Format(time.RFC3339),
			"expiresAt":       rec.ExpiresAt.UTC().Format(time.RFC3339),
			"createdAt":       rec.CreatedAt.UTC().Format(time.RFC3339),
		}
	}
	return gin.H{
		"photoId":         rec.ID,
		"sessionId":       rec.SessionID,
		"pairingId":       rec.PairingID,
		"uploaderUserId":  rec.UploaderUserID,
		"sizeBytes":       rec.SizeBytes,
		"contentSha256":   rec.ContentSHA256,
		"encryptionAlg":   rec.EncryptionAlg,
		"encryptionNonce": rec.EncryptionNonce,
		"halfFrameSlot":   rec.HalfFrameSlot,
		"renderMeta":      rec.RenderMeta,
		"status":          effective,
		"downloadAllowed": effective == "revealed",
		"revealAt":        rec.RevealAt.UTC().Format(time.RFC3339),
		"expiresAt":       rec.ExpiresAt.UTC().Format(time.RFC3339),
		"createdAt":       rec.CreatedAt.UTC().Format(time.RFC3339),
	}
}
