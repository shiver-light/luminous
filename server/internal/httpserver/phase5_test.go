package httpserver

import (
	"bytes"
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/hex"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"sync"
	"testing"
	"time"

	"github.com/luminous-photo/luminous/server/internal/auth"
	"github.com/luminous-photo/luminous/server/internal/config"
	"github.com/luminous-photo/luminous/server/internal/health"
	"github.com/luminous-photo/luminous/server/internal/pairing"
	"github.com/luminous-photo/luminous/server/internal/photosync"
	"github.com/luminous-photo/luminous/server/internal/session"
	"github.com/luminous-photo/luminous/server/internal/storage"
	"github.com/luminous-photo/luminous/server/internal/version"
)

type memPhotoSyncStore struct {
	mu       sync.Mutex
	sessions *memSessionStore
	tickets  map[string]photosync.UploadTicketRecord
	photos   map[string]photosync.SharedPhotoRecord
}

func newMemPhotoSyncStore(s *memSessionStore) *memPhotoSyncStore {
	return &memPhotoSyncStore{
		sessions: s,
		tickets:  make(map[string]photosync.UploadTicketRecord),
		photos:   make(map[string]photosync.SharedPhotoRecord),
	}
}

func (m *memPhotoSyncStore) IssueUploadTicket(_ context.Context, sessionID, userID string, maxBytes int64, now, expiresAt time.Time) (photosync.UploadTicketRecord, error) {
	m.sessions.mu.Lock()
	ses, ok := m.sessions.sessions[sessionID]
	m.sessions.mu.Unlock()
	if !ok || (ses.UserAID != userID && ses.UserBID != userID) || ses.Status == session.StatusExpired {
		return photosync.UploadTicketRecord{}, photosync.ErrSessionNotAccessible
	}
	tid, _ := auth.NewUUIDv4()
	pid, _ := auth.NewUUIDv4()
	rec := photosync.UploadTicketRecord{
		ID:             tid,
		SessionID:      ses.ID,
		PairingID:      ses.PairingID,
		UploaderUserID: userID,
		StorageKey:     "sessions/" + ses.ID + "/" + pid + ".enc",
		MaxBytes:       maxBytes,
		Status:         "issued",
		ExpiresAt:      expiresAt,
		CreatedAt:      now,
	}
	m.mu.Lock()
	m.tickets[tid] = rec
	m.mu.Unlock()
	return rec, nil
}

func (m *memPhotoSyncStore) GetTicketForUpload(_ context.Context, ticketID, userID string, now time.Time) (photosync.UploadTicketRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	t, ok := m.tickets[ticketID]
	if !ok || t.UploaderUserID != userID || t.Status != "issued" || !t.ExpiresAt.After(now) {
		return photosync.UploadTicketRecord{}, photosync.ErrTicketInvalid
	}
	return t, nil
}

func (m *memPhotoSyncStore) FindByIdempotencyKey(_ context.Context, userID, idempotencyKey string) (*photosync.SharedPhotoRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, p := range m.photos {
		if p.UploaderUserID == userID && p.IdempotencyKey == idempotencyKey {
			cp := p
			return &cp, nil
		}
	}
	return nil, nil
}

func (m *memPhotoSyncStore) CompleteUpload(_ context.Context, input photosync.CompleteUploadInput) (photosync.SharedPhotoRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, p := range m.photos {
		if p.UploaderUserID == input.UserID && p.IdempotencyKey == input.IdempotencyKey {
			return p, nil
		}
	}
	t, ok := m.tickets[input.TicketID]
	if !ok || t.UploaderUserID != input.UserID || t.Status != "issued" || !t.ExpiresAt.After(input.Now) {
		return photosync.SharedPhotoRecord{}, photosync.ErrTicketInvalid
	}
	t.Status = "used"
	m.tickets[input.TicketID] = t

	pid, _ := auth.NewUUIDv4()
	status := "developing"
	if !input.RevealAt.After(input.Now) {
		status = "revealed"
	}
	rec := photosync.SharedPhotoRecord{
		ID:              pid,
		SessionID:       t.SessionID,
		PairingID:       t.PairingID,
		UploaderUserID:  input.UserID,
		IdempotencyKey:  input.IdempotencyKey,
		StorageKey:      t.StorageKey,
		SizeBytes:       input.SizeBytes,
		ContentSHA256:   input.ContentSHA256,
		EncryptionAlg:   input.EncryptionAlg,
		EncryptionNonce: input.EncryptionNonce,
		HalfFrameSlot:   input.HalfFrameSlot,
		Status:          status,
		RevealAt:        input.RevealAt,
		ExpiresAt:       input.ExpiresAt,
		CreatedAt:       input.Now,
	}
	m.photos[pid] = rec
	return rec, nil
}

func (m *memPhotoSyncStore) ListSessionPhotos(_ context.Context, sessionID, userID string, now time.Time) ([]photosync.SharedPhotoRecord, error) {
	m.sessions.mu.Lock()
	ses, ok := m.sessions.sessions[sessionID]
	m.sessions.mu.Unlock()
	if !ok || (ses.UserAID != userID && ses.UserBID != userID) {
		return nil, photosync.ErrSessionNotAccessible
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	var rows []photosync.SharedPhotoRecord
	for _, p := range m.photos {
		if p.SessionID == sessionID && p.Status != "deleted" {
			rows = append(rows, p)
		}
	}
	meta := &photosync.SessionRevealMeta{
		UserAID:   ses.UserAID,
		UserBID:   ses.UserBID,
		UserAShot: ses.UserAShotAt != nil,
		UserBShot: ses.UserBShotAt != nil,
		Status:    ses.Status,
	}
	out, _, _ := photosync.ApplyMutualRevealStatus(rows, meta, userID, now)
	return out, nil
}

func (m *memPhotoSyncStore) GetPhotoForUser(_ context.Context, photoID, userID string, now time.Time) (photosync.SharedPhotoRecord, error) {
	m.mu.Lock()
	p, ok := m.photos[photoID]
	if !ok {
		m.mu.Unlock()
		return photosync.SharedPhotoRecord{}, photosync.ErrPhotoNotFound
	}
	var sessionRows []photosync.SharedPhotoRecord
	for _, row := range m.photos {
		if row.SessionID == p.SessionID && row.Status != "deleted" {
			sessionRows = append(sessionRows, row)
		}
	}
	m.mu.Unlock()
	m.sessions.mu.Lock()
	ses, ok := m.sessions.sessions[p.SessionID]
	m.sessions.mu.Unlock()
	if !ok || (ses.UserAID != userID && ses.UserBID != userID) {
		return photosync.SharedPhotoRecord{}, photosync.ErrPhotoNotFound
	}
	meta := &photosync.SessionRevealMeta{
		UserAID:   ses.UserAID,
		UserBID:   ses.UserBID,
		UserAShot: ses.UserAShotAt != nil,
		UserBShot: ses.UserBShotAt != nil,
		Status:    ses.Status,
	}
	resolved, _, _ := photosync.ApplyMutualRevealStatus(sessionRows, meta, userID, now)
	for _, item := range resolved {
		if item.ID == photoID {
			return item, nil
		}
	}
	p.Status = photosync.EffectiveStatus(p, now)
	return p, nil
}

func (m *memPhotoSyncStore) PurgeExpiredPhotos(_ context.Context, now time.Time) (int64, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	var count int64
	for id, p := range m.photos {
		if !p.ExpiresAt.After(now) && p.Status != "expired" {
			p.Status = "expired"
			m.photos[id] = p
			count++
		}
	}
	return count, nil
}

func TestPhase5PhotoSyncUploadIdempotencyAndDevelopingGate(t *testing.T) {
	cfg := config.Default()
	cfg.Environment = "test"
	nowVar := time.Date(2026, 12, 16, 12, 0, 0, 0, time.UTC)
	nowFn := func() time.Time { return nowVar }
	logger := slog.New(slog.NewJSONHandler(io.Discard, nil))
	h := health.NewHandler("luminous", stubChecker{}, logger)
	v := version.NewHandler("luminous", "0.1.0", nowFn)
	tokens := auth.NewTokenManager("test-secret-key-32-chars-minimum!", 2*time.Hour, nowFn)
	authStore := newMemAuthStore()
	pairingStore := newMemPairingStore()
	sessionStore := newMemSessionStore(pairingStore)
	photoSyncStore := newMemPhotoSyncStore(sessionStore)
	blobStore, err := storage.NewLocalStorage(t.TempDir(), 25<<20)
	if err != nil {
		t.Fatalf("NewLocalStorage: %v", err)
	}

	router := NewRouter(
		cfg, logger, h, v,
		auth.NewHandler(authStore, tokens, 30*24*time.Hour, 5*time.Minute, nowFn),
		pairing.NewHandler(pairingStore, 24*time.Hour, nowFn),
		session.NewHandler(sessionStore, nowFn),
		photosync.NewHandler(photoSyncStore, blobStore, 25<<20, nowFn),
		nil,
		nil,
		nil,
		tokens,
	)

	// Unauthenticated upload ticket must fail 401
	code, _ := doJSON(t, router, http.MethodPost, "/api/v1/photos/upload-ticket", map[string]string{"sessionId": "s1"}, "")
	if code != http.StatusUnauthorized {
		t.Fatalf("expected 401 without token, got %d", code)
	}

	// Register A & B, pair, create session
	privA, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	spkiA, _ := x509.MarshalPKIXPublicKey(&privA.PublicKey)
	_, resA := doJSON(t, router, http.MethodPost, "/api/v1/auth/register", map[string]string{
		"platform": "ios", "devicePublicKey": base64.StdEncoding.EncodeToString(spkiA),
	}, "")
	tokenA := resA["data"].(map[string]any)["accessToken"].(string)

	privB, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	spkiB, _ := x509.MarshalPKIXPublicKey(&privB.PublicKey)
	_, resB := doJSON(t, router, http.MethodPost, "/api/v1/auth/register", map[string]string{
		"platform": "android", "devicePublicKey": base64.StdEncoding.EncodeToString(spkiB),
	}, "")
	tokenB := resB["data"].(map[string]any)["accessToken"].(string)

	_, inv := doJSON(t, router, http.MethodPost, "/api/v1/pairing/invite", nil, tokenA)
	_, _ = doJSON(t, router, http.MethodPost, "/api/v1/pairing/join", map[string]string{"inviteCode": inv["data"].(map[string]any)["inviteCode"].(string)}, tokenB)
	_, ses := doJSON(t, router, http.MethodPost, "/api/v1/sessions", map[string]any{
		"sessionDate": "2026-12-16", "timezone": "Asia/Shanghai",
		"promptId": "half_001", "promptTitle": "距离", "promptType": "poetry", "captureFormat": "halfFrame",
	}, tokenA)
	sessionID := ses["data"].(map[string]any)["sessionId"].(string)
	if c, b := doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/join", map[string]string{"localDate": "2026-12-16"}, tokenB); c != http.StatusOK {
		t.Fatalf("join failed status=%d body=%v", c, b)
	}

	// Issue upload ticket for A
	code, ticketRes := doJSON(t, router, http.MethodPost, "/api/v1/photos/upload-ticket", map[string]string{"sessionId": sessionID}, tokenA)
	if code != http.StatusCreated {
		t.Fatalf("issue ticket status=%d, body=%v", code, ticketRes)
	}
	uploadPath := ticketRes["data"].(map[string]any)["uploadPath"].(string)

	// Upload encrypted bytes with developing delay (should return 409 on download while developing)
	cipherPayload := []byte("encrypted-aes-gcm-ciphertext-A")
	sum := sha256.Sum256(cipherPayload)
	shaHex := hex.EncodeToString(sum[:])

	putReq := httptest.NewRequest(http.MethodPut, uploadPath, bytes.NewReader(cipherPayload))
	putReq.Header.Set("Authorization", "Bearer "+tokenA)
	putReq.Header.Set("X-Idempotency-Key", "idem-a-1")
	putReq.Header.Set("X-Content-SHA256", shaHex)
	putReq.Header.Set("X-Encryption-Nonce", "nonce-base64")
	putReq.Header.Set("X-Half-Frame-Slot", "left")
	putReq.Header.Set("X-Reveal-Delay-Seconds", "3600")
	putRec := httptest.NewRecorder()
	router.ServeHTTP(putRec, putReq)
	if putRec.Code != http.StatusCreated {
		t.Fatalf("upload developing photo status=%d, body=%s", putRec.Code, putRec.Body.String())
	}

	// Idempotent retry must succeed (200)
	retryReq := httptest.NewRequest(http.MethodPut, uploadPath, bytes.NewReader(cipherPayload))
	retryReq.Header.Set("Authorization", "Bearer "+tokenA)
	retryReq.Header.Set("X-Idempotency-Key", "idem-a-1")
	retryReq.Header.Set("X-Content-SHA256", shaHex)
	retryReq.Header.Set("X-Encryption-Nonce", "nonce-base64")
	retryRec := httptest.NewRecorder()
	router.ServeHTTP(retryRec, retryReq)
	if retryRec.Code != http.StatusOK {
		t.Fatalf("expected idempotent retry 200, got %d", retryRec.Code)
	}

	// List session photos as partner B
	code, listRes := doJSON(t, router, http.MethodGet, "/api/v1/sessions/"+sessionID+"/photos", nil, tokenB)
	if code != http.StatusOK {
		t.Fatalf("list photos status=%d", code)
	}
	photos := listRes["data"].([]any)
	photoAID := photos[0].(map[string]any)["photoId"].(string)

	// Partner B cannot download while developing (409)
	dlReq := httptest.NewRequest(http.MethodGet, "/api/v1/photos/"+photoAID+"/download", nil)
	dlReq.Header.Set("Authorization", "Bearer "+tokenB)
	dlRec := httptest.NewRecorder()
	router.ServeHTTP(dlRec, dlReq)
	if dlRec.Code != http.StatusConflict {
		t.Fatalf("expected 409 developing_not_ready, got %d", dlRec.Code)
	}

	// Partner B uploads immediate-reveal right half-frame and downloads it
	_, ticketBRes := doJSON(t, router, http.MethodPost, "/api/v1/photos/upload-ticket", map[string]string{"sessionId": sessionID}, tokenB)
	uploadPathB := ticketBRes["data"].(map[string]any)["uploadPath"].(string)
	cipherB := []byte("encrypted-aes-gcm-ciphertext-B")
	sumB := sha256.Sum256(cipherB)
	putB := httptest.NewRequest(http.MethodPut, uploadPathB, bytes.NewReader(cipherB))
	putB.Header.Set("Authorization", "Bearer "+tokenB)
	putB.Header.Set("X-Idempotency-Key", "idem-b-1")
	putB.Header.Set("X-Content-SHA256", hex.EncodeToString(sumB[:]))
	putB.Header.Set("X-Encryption-Nonce", "nonce-b64-b")
	putB.Header.Set("X-Half-Frame-Slot", "right")
	putBRec := httptest.NewRecorder()
	router.ServeHTTP(putBRec, putB)
	if putBRec.Code != http.StatusCreated {
		t.Fatalf("upload B status=%d", putBRec.Code)
	}

	if c, b := doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/shoot", map[string]string{"localDate": "2026-12-16"}, tokenA); c != http.StatusOK {
		t.Fatalf("shootA failed status=%d body=%v", c, b)
	}
	if c, b := doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/shoot", map[string]string{"localDate": "2026-12-16"}, tokenB); c != http.StatusOK {
		t.Fatalf("shootB failed status=%d body=%v", c, b)
	}

	code, listRes2 := doJSON(t, router, http.MethodGet, "/api/v1/sessions/"+sessionID+"/photos", nil, tokenA)
	if code != http.StatusOK {
		t.Fatalf("list photos 2 status=%d", code)
	}
	var photoBID string
	for _, item := range listRes2["data"].([]any) {
		m := item.(map[string]any)
		if m["halfFrameSlot"] == "right" {
			photoBID = m["photoId"].(string)
			if m["downloadAllowed"] != false {
				t.Fatalf("expected mutual reveal gate to block partner download before max(revealAt)")
			}
		}
	}
	// Before max(revealAtA, revealAtB), A still cannot download B's photo
	dlBPreReq := httptest.NewRequest(http.MethodGet, "/api/v1/photos/"+photoBID+"/download", nil)
	dlBPreReq.Header.Set("Authorization", "Bearer "+tokenA)
	dlBPreRec := httptest.NewRecorder()
	router.ServeHTTP(dlBPreRec, dlBPreReq)
	if dlBPreRec.Code != http.StatusConflict {
		t.Fatalf("expected 409 before mutual reveal time, got %d", dlBPreRec.Code)
	}

	// Advance clock past 1 hour so both photos are mutually revealed
	nowVar = nowVar.Add(61 * time.Minute)
	dlBReq := httptest.NewRequest(http.MethodGet, "/api/v1/photos/"+photoBID+"/download", nil)
	dlBReq.Header.Set("Authorization", "Bearer "+tokenA)
	dlBRec := httptest.NewRecorder()
	router.ServeHTTP(dlBRec, dlBReq)
	if dlBRec.Code != http.StatusOK || !bytes.Equal(dlBRec.Body.Bytes(), cipherB) {
		t.Fatalf("expected 200 and matching ciphertext after mutual reveal, got %d", dlBRec.Code)
	}
}
