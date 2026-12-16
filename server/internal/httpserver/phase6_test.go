package httpserver

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/x509"
	"encoding/base64"
	"io"
	"log/slog"
	"net/http"
	"sync"
	"testing"
	"time"

	"github.com/luminous-photo/luminous/server/internal/album"
	"github.com/luminous-photo/luminous/server/internal/auth"
	"github.com/luminous-photo/luminous/server/internal/config"
	"github.com/luminous-photo/luminous/server/internal/health"
	"github.com/luminous-photo/luminous/server/internal/pairing"
	"github.com/luminous-photo/luminous/server/internal/push"
	"github.com/luminous-photo/luminous/server/internal/session"
	"github.com/luminous-photo/luminous/server/internal/version"
)

type memPushStore struct {
	mu     sync.Mutex
	tokens map[string]push.DevicePushTokenRecord
}

func (m *memPushStore) UpsertToken(_ context.Context, rec push.DevicePushTokenRecord) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.tokens[rec.DeviceID] = rec
	return nil
}

func (m *memPushStore) DisableToken(_ context.Context, deviceID, userID string, now time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if rec, ok := m.tokens[deviceID]; ok && rec.UserID == userID {
		rec.Enabled = false
		rec.UpdatedAt = now
		m.tokens[deviceID] = rec
	}
	return nil
}

type recordingDispatcher struct {
	mu     sync.Mutex
	events []string
}

func (r *recordingDispatcher) NotifyUser(_ context.Context, userID, title, body string, _ map[string]string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.events = append(r.events, userID+":"+title+":"+body)
	return nil
}

type memAlbumStore struct {
	mu       sync.Mutex
	sessions *memSessionStore
	pairings *memPairingStore
	artworks map[string]album.SharedArtworkRecord
	letters  map[string][]album.PhotoLetterRecord
}

func newMemAlbumStore(s *memSessionStore, p *memPairingStore) *memAlbumStore {
	return &memAlbumStore{
		sessions: s,
		pairings: p,
		artworks: make(map[string]album.SharedArtworkRecord),
		letters:  make(map[string][]album.PhotoLetterRecord),
	}
}

func (m *memAlbumStore) UpsertArtwork(_ context.Context, input album.UpsertArtworkInput) (album.SharedArtworkRecord, error) {
	m.sessions.mu.Lock()
	ses, ok := m.sessions.sessions[input.SessionID]
	m.sessions.mu.Unlock()
	if !ok || (ses.UserAID != input.UserID && ses.UserBID != input.UserID) {
		return album.SharedArtworkRecord{}, album.ErrSessionInvalid
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	id, _ := auth.NewUUIDv4()
	rec := album.SharedArtworkRecord{
		ID:            id,
		PairingID:     ses.PairingID,
		SessionID:     ses.ID,
		Title:         input.Title,
		CaptureFormat: input.CaptureFormat,
		FilmStockID:   input.FilmStockID,
		ChromaHex:     input.ChromaHex,
		LeftPhotoID:   input.LeftPhotoID,
		RightPhotoID:  input.RightPhotoID,
		ArtworkDate:   input.ArtworkDate,
		CreatedAt:     input.Now,
		UpdatedAt:     input.Now,
	}
	m.artworks[id] = rec
	return rec, nil
}

func (m *memAlbumStore) SyncArtworks(_ context.Context, userID string, since *time.Time, limit int) ([]album.SharedArtworkRecord, bool, error) {
	p, ok := m.sessions.activePairingFor(userID)
	if !ok {
		return nil, false, album.ErrNoActivePairing
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	var out []album.SharedArtworkRecord
	for _, a := range m.artworks {
		if a.PairingID == p.ID && (since == nil || a.UpdatedAt.After(*since)) {
			out = append(out, a)
		}
	}
	if limit > 0 && len(out) > limit {
		return out[:limit], true, nil
	}
	return out, false, nil
}

func (m *memAlbumStore) AddLetter(_ context.Context, artworkID, userID, body string, replyPhotoID *string, now time.Time) (album.PhotoLetterRecord, string, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	art, ok := m.artworks[artworkID]
	if !ok {
		return album.PhotoLetterRecord{}, "", album.ErrArtworkNotFound
	}
	p, ok := m.sessions.activePairingFor(userID)
	if !ok || p.ID != art.PairingID {
		return album.PhotoLetterRecord{}, "", album.ErrArtworkNotFound
	}
	partnerID := p.UserAID
	if p.UserAID == userID && p.UserBID != nil {
		partnerID = *p.UserBID
	}
	id, _ := auth.NewUUIDv4()
	rec := album.PhotoLetterRecord{
		ID:           id,
		ArtworkID:    art.ID,
		PairingID:    art.PairingID,
		SenderUserID: userID,
		Body:         body,
		ReplyPhotoID: replyPhotoID,
		CreatedAt:    now,
	}
	m.letters[art.ID] = append(m.letters[art.ID], rec)
	return rec, partnerID, nil
}

func (m *memAlbumStore) ListLetters(_ context.Context, artworkID, userID string) ([]album.PhotoLetterRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	art, ok := m.artworks[artworkID]
	if !ok {
		return nil, album.ErrArtworkNotFound
	}
	p, ok := m.sessions.activePairingFor(userID)
	if !ok || p.ID != art.PairingID {
		return nil, album.ErrArtworkNotFound
	}
	return m.letters[art.ID], nil
}

func TestPhase6SharedAlbumSyncPushAndLetters(t *testing.T) {
	cfg := config.Default()
	cfg.Environment = "test"
	logger := slog.New(slog.NewJSONHandler(io.Discard, nil))
	h := health.NewHandler("luminous", stubChecker{}, logger)
	v := version.NewHandler("luminous", "0.1.0", NowUTC)
	tokens := auth.NewTokenManager("test-secret-key-32-chars-minimum!", 15*time.Minute, NowUTC)
	authStore := newMemAuthStore()
	pairingStore := newMemPairingStore()
	sessionStore := newMemSessionStore(pairingStore)
	pushStore := &memPushStore{tokens: make(map[string]push.DevicePushTokenRecord)}
	dispatcher := &recordingDispatcher{}
	albumStore := newMemAlbumStore(sessionStore, pairingStore)

	router := NewRouter(
		cfg, logger, h, v,
		auth.NewHandler(authStore, tokens, 30*24*time.Hour, 5*time.Minute, NowUTC),
		pairing.NewHandler(pairingStore, 24*time.Hour, NowUTC),
		session.NewHandler(sessionStore, NowUTC),
		nil,
		album.NewHandler(albumStore, dispatcher, NowUTC),
		push.NewHandler(pushStore, NowUTC),
		nil,
		tokens,
	)

	// Unauthenticated album sync must fail 401
	code, _ := doJSON(t, router, http.MethodGet, "/api/v1/album/sync", nil, "")
	if code != http.StatusUnauthorized {
		t.Fatalf("expected 401, got %d", code)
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

	// Register APNs & FCM tokens
	code, _ = doJSON(t, router, http.MethodPost, "/api/v1/push/register-token", map[string]string{
		"platform": "ios", "provider": "apns", "pushToken": "apns-hex-token", "environment": "sandbox",
	}, tokenA)
	if code != http.StatusOK {
		t.Fatalf("register APNs failed: %d", code)
	}
	code, _ = doJSON(t, router, http.MethodPost, "/api/v1/push/register-token", map[string]string{
		"platform": "android", "provider": "fcm", "pushToken": "fcm-token-xyz", "environment": "production",
	}, tokenB)
	if code != http.StatusOK {
		t.Fatalf("register FCM failed: %d", code)
	}

	_, inv := doJSON(t, router, http.MethodPost, "/api/v1/pairing/invite", nil, tokenA)
	_, _ = doJSON(t, router, http.MethodPost, "/api/v1/pairing/join", map[string]string{"inviteCode": inv["data"].(map[string]any)["inviteCode"].(string)}, tokenB)
	_, ses := doJSON(t, router, http.MethodPost, "/api/v1/sessions", map[string]any{
		"sessionDate": "2026-12-16", "timezone": "Asia/Shanghai",
		"promptId": "half_001", "promptTitle": "距离", "promptType": "poetry", "captureFormat": "halfFrame",
	}, tokenA)
	sessionID := ses["data"].(map[string]any)["sessionId"].(string)

	// Upsert shared artwork
	code, artRes := doJSON(t, router, http.MethodPost, "/api/v1/album/artworks", map[string]any{
		"sessionId": sessionID, "title": "距离", "captureFormat": "halfFrame",
		"filmStockId": "polaroid_600", "chromaHex": "#344B41", "artworkDate": "2026-12-16",
	}, tokenA)
	if code != http.StatusOK {
		t.Fatalf("upsert artwork status=%d, body=%v", code, artRes)
	}
	artworkID := artRes["data"].(map[string]any)["artworkId"].(string)

	// Sync as partner B
	code, syncRes := doJSON(t, router, http.MethodGet, "/api/v1/album/sync", nil, tokenB)
	if code != http.StatusOK {
		t.Fatalf("sync status=%d", code)
	}
	items := syncRes["data"].(map[string]any)["items"].([]any)
	if len(items) != 1 {
		t.Fatalf("expected 1 synced artwork, got %d", len(items))
	}

	// Add photo letter as A -> notifies B
	code, letRes := doJSON(t, router, http.MethodPost, "/api/v1/album/artworks/"+artworkID+"/letters", map[string]any{
		"body": "这一天的风很轻。",
	}, tokenA)
	if code != http.StatusCreated {
		t.Fatalf("add letter status=%d, body=%v", code, letRes)
	}
	if len(dispatcher.events) != 1 {
		t.Fatalf("expected 1 push dispatch event, got %d", len(dispatcher.events))
	}

	// List letters as B
	code, listLetRes := doJSON(t, router, http.MethodGet, "/api/v1/album/artworks/"+artworkID+"/letters", nil, tokenB)
	if code != http.StatusOK || len(listLetRes["data"].([]any)) != 1 {
		t.Fatalf("expected 1 letter for B, got code=%d body=%v", code, listLetRes)
	}

	// Disable push token
	code, _ = doJSON(t, router, http.MethodDelete, "/api/v1/push/token", nil, tokenA)
	if code != http.StatusOK {
		t.Fatalf("disable push token status=%d", code)
	}
}
