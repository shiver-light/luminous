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

	"github.com/luminous-photo/luminous/server/internal/auth"
	"github.com/luminous-photo/luminous/server/internal/config"
	"github.com/luminous-photo/luminous/server/internal/health"
	"github.com/luminous-photo/luminous/server/internal/pairing"
	"github.com/luminous-photo/luminous/server/internal/session"
	"github.com/luminous-photo/luminous/server/internal/version"
)

type memSessionStore struct {
	mu       sync.Mutex
	pairings *memPairingStore
	sessions map[string]session.SharedSessionRecord
}

func newMemSessionStore(p *memPairingStore) *memSessionStore {
	return &memSessionStore{
		pairings: p,
		sessions: make(map[string]session.SharedSessionRecord),
	}
}

func (m *memSessionStore) activePairingFor(userID string) (*pairing.PairingRecord, bool) {
	m.pairings.mu.Lock()
	defer m.pairings.mu.Unlock()
	for _, p := range m.pairings.pairings {
		if p.Status == "active" && (p.UserAID == userID || (p.UserBID != nil && *p.UserBID == userID)) {
			cp := p
			return &cp, true
		}
	}
	return nil, false
}

func (m *memSessionStore) GetCurrentForUser(_ context.Context, userID, sessionDate string, now time.Time) (*session.SharedSessionRecord, error) {
	p, ok := m.activePairingFor(userID)
	if !ok {
		return nil, session.ErrNoActivePairing
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, s := range m.sessions {
		if s.PairingID == p.ID && (sessionDate == "" || s.SessionDate == sessionDate) {
			cp := s
			if cp.Status != session.StatusCompleted && cp.Status != session.StatusExpired && !cp.ExpiresAt.After(now) {
				cp.Status = session.StatusExpired
			}
			return &cp, nil
		}
	}
	return nil, nil
}

func (m *memSessionStore) Create(_ context.Context, input session.CreateSessionInput) (session.SharedSessionRecord, error) {
	p, ok := m.activePairingFor(input.UserID)
	if !ok || p.UserBID == nil {
		return session.SharedSessionRecord{}, session.ErrNoActivePairing
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, s := range m.sessions {
		if s.PairingID == p.ID && s.SessionDate == input.SessionDate && s.Status != session.StatusExpired {
			return session.SharedSessionRecord{}, session.ErrSessionAlreadyExists
		}
	}
	id, _ := auth.NewUUIDv4()
	var seed int64 = 123456789
	if input.SharedSeed != nil && *input.SharedSeed != 0 {
		seed = *input.SharedSeed
	}
	rec := session.SharedSessionRecord{
		ID:                id,
		PairingID:         p.ID,
		SessionDate:       input.SessionDate,
		InitiatorUserID:   input.UserID,
		UserAID:           p.UserAID,
		UserBID:           *p.UserBID,
		InitiatorTimezone: input.Timezone,
		SharedSeed:        seed,
		PromptID:          input.PromptID,
		PromptTitle:       input.PromptTitle,
		PromptType:        input.PromptType,
		CaptureFormat:     input.CaptureFormat,
		Status:            session.StatusWaitingPartner,
		ExpiresAt:         input.ExpiresAt,
		CreatedAt:         input.Now,
		UpdatedAt:         input.Now,
	}
	m.sessions[id] = rec
	return rec, nil
}

func (m *memSessionStore) Join(_ context.Context, sessionID, userID, timezone string, now time.Time) (session.SharedSessionRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	rec, ok := m.sessions[sessionID]
	if !ok || (rec.UserAID != userID && rec.UserBID != userID) {
		return session.SharedSessionRecord{}, session.ErrSessionNotFound
	}
	if rec.Status == session.StatusExpired || !rec.ExpiresAt.After(now) {
		return session.SharedSessionRecord{}, session.ErrSessionExpired
	}
	if rec.InitiatorUserID == userID || rec.Status != session.StatusWaitingPartner {
		return session.SharedSessionRecord{}, session.ErrInvalidTransition
	}
	rec.PartnerTimezone = &timezone
	rec.Status = session.StatusReady
	rec.UpdatedAt = now
	m.sessions[sessionID] = rec
	return rec, nil
}

func (m *memSessionStore) RecordShot(_ context.Context, sessionID, userID, localDate string, now time.Time) (session.SharedSessionRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	rec, ok := m.sessions[sessionID]
	if !ok || (rec.UserAID != userID && rec.UserBID != userID) {
		return session.SharedSessionRecord{}, session.ErrSessionNotFound
	}
	if rec.Status == session.StatusExpired || !rec.ExpiresAt.After(now) {
		return session.SharedSessionRecord{}, session.ErrSessionExpired
	}
	if rec.Status != session.StatusReady && rec.Status != session.StatusInProgress {
		return session.SharedSessionRecord{}, session.ErrInvalidTransition
	}
	if !session.IsWithinSessionDateWindow(rec.SessionDate, localDate) {
		return session.SharedSessionRecord{}, session.ErrDateMismatch
	}
	if userID == rec.UserAID {
		if rec.UserAShotAt != nil {
			return session.SharedSessionRecord{}, session.ErrAlreadyShot
		}
		rec.UserAShotAt = &now
	} else {
		if rec.UserBShotAt != nil {
			return session.SharedSessionRecord{}, session.ErrAlreadyShot
		}
		rec.UserBShotAt = &now
	}
	if rec.UserAShotAt != nil && rec.UserBShotAt != nil {
		rec.Status = session.StatusCompleted
		rec.CompletedAt = &now
	} else {
		rec.Status = session.StatusInProgress
	}
	rec.UpdatedAt = now
	m.sessions[sessionID] = rec
	return rec, nil
}

func TestPhase4SharedSessionStateMachineAndTimezone(t *testing.T) {
	cfg := config.Default()
	cfg.Environment = "test"
	logger := slog.New(slog.NewJSONHandler(io.Discard, nil))
	h := health.NewHandler("luminous", stubChecker{}, logger)
	v := version.NewHandler("luminous", "0.1.0", NowUTC)
	tokens := auth.NewTokenManager("test-secret-key-32-chars-minimum!", 15*time.Minute, NowUTC)
	authStore := newMemAuthStore()
	pairingStore := newMemPairingStore()
	sessionStore := newMemSessionStore(pairingStore)
	router := NewRouter(
		cfg, logger, h, v,
		auth.NewHandler(authStore, tokens, 30*24*time.Hour, 5*time.Minute, NowUTC),
		pairing.NewHandler(pairingStore, 24*time.Hour, NowUTC),
		session.NewHandler(sessionStore, NowUTC),
		nil,
		nil,
		nil,
		nil,
		tokens,
	)

	// Unauthenticated must return 401
	code, _ := doJSON(t, router, http.MethodGet, "/api/v1/sessions/current", nil, "")
	if code != http.StatusUnauthorized {
		t.Fatalf("expected 401 without bearer token, got %d", code)
	}

	// Register A & B and pair them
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

	// Session creation without active pairing must return 409
	code, _ = doJSON(t, router, http.MethodPost, "/api/v1/sessions", map[string]any{
		"sessionDate": "2026-12-16", "timezone": "Asia/Shanghai",
		"promptId": "poetry_001", "promptTitle": "风的形状", "promptType": "poetry",
	}, tokenA)
	if code != http.StatusConflict {
		t.Fatalf("expected 409 without pairing, got %d", code)
	}

	_, invRes := doJSON(t, router, http.MethodPost, "/api/v1/pairing/invite", nil, tokenA)
	inviteCode := invRes["data"].(map[string]any)["inviteCode"].(string)
	_, _ = doJSON(t, router, http.MethodPost, "/api/v1/pairing/join", map[string]string{"inviteCode": inviteCode}, tokenB)

	// Create shared session -> waiting_partner
	code, sesRes := doJSON(t, router, http.MethodPost, "/api/v1/sessions", map[string]any{
		"sessionDate": "2026-12-16", "timezone": "Asia/Shanghai",
		"promptId": "poetry_001", "promptTitle": "风的形状", "promptType": "poetry",
		"captureFormat": "halfFrame",
	}, tokenA)
	if code != http.StatusCreated {
		t.Fatalf("create session status=%d, body=%v", code, sesRes)
	}
	sesData := sesRes["data"].(map[string]any)
	sessionID := sesData["sessionId"].(string)
	if sesData["status"] != session.StatusWaitingPartner {
		t.Fatalf("expected waiting_partner, got %v", sesData["status"])
	}

	// Shooting before partner joins must fail (409)
	code, _ = doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/shoot", map[string]string{
		"localDate": "2026-12-16",
	}, tokenA)
	if code != http.StatusConflict {
		t.Fatalf("expected 409 before partner joins, got %d", code)
	}

	// Partner B joins -> ready
	code, joinRes := doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/join", map[string]string{
		"timezone": "America/New_York",
	}, tokenB)
	if code != http.StatusOK || joinRes["data"].(map[string]any)["status"] != session.StatusReady {
		t.Fatalf("expected ready after join, got code=%d body=%v", code, joinRes)
	}

	// Out-of-window localDate must be rejected (409)
	code, _ = doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/shoot", map[string]string{
		"localDate": "2026-12-19",
	}, tokenA)
	if code != http.StatusConflict {
		t.Fatalf("expected 409 for out-of-window date, got %d", code)
	}

	// User A shoots -> in_progress
	code, shootA := doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/shoot", map[string]string{
		"localDate": "2026-12-16",
	}, tokenA)
	if code != http.StatusOK || shootA["data"].(map[string]any)["status"] != session.StatusInProgress {
		t.Fatalf("expected in_progress after A shoots, got code=%d body=%v", code, shootA)
	}

	// User B shoots (with -1 day timezone difference allowed) -> completed
	code, shootB := doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/shoot", map[string]string{
		"localDate": "2026-12-15",
	}, tokenB)
	if code != http.StatusOK || shootB["data"].(map[string]any)["status"] != session.StatusCompleted {
		t.Fatalf("expected completed after B shoots, got code=%d body=%v", code, shootB)
	}
}
