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
	"encoding/json"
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
	"github.com/luminous-photo/luminous/server/internal/version"
)

type memAuthStore struct {
	mu         sync.Mutex
	users      map[string]auth.UserRecord
	devices    map[string]auth.DeviceRecord
	challenges map[string]auth.ChallengeRecord
	sessions   map[string]auth.SessionRecord
}

func newMemAuthStore() *memAuthStore {
	return &memAuthStore{
		users:      make(map[string]auth.UserRecord),
		devices:    make(map[string]auth.DeviceRecord),
		challenges: make(map[string]auth.ChallengeRecord),
		sessions:   make(map[string]auth.SessionRecord),
	}
}

func (m *memAuthStore) CreateAnonymousUserAndDevice(_ context.Context, user auth.UserRecord, device auth.DeviceRecord, session auth.SessionRecord) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.users[user.ID] = user
	m.devices[device.ID] = device
	m.sessions[session.ID] = session
	return nil
}

func (m *memAuthStore) GetDevice(_ context.Context, deviceID string) (auth.DeviceRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	dev, ok := m.devices[deviceID]
	if !ok {
		return auth.DeviceRecord{}, auth.ErrDeviceNotFound
	}
	return dev, nil
}

func (m *memAuthStore) CreateChallenge(_ context.Context, ch auth.ChallengeRecord) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.challenges[ch.ID] = ch
	return nil
}

func (m *memAuthStore) ConsumeChallengeAndCreateSession(_ context.Context, deviceID, challengeID string, now time.Time, session auth.SessionRecord) (auth.DeviceRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	ch, ok := m.challenges[challengeID]
	if !ok || ch.DeviceID != deviceID || ch.ConsumedAt != nil || !ch.ExpiresAt.After(now) {
		return auth.DeviceRecord{}, auth.ErrChallengeInvalid
	}
	ch.ConsumedAt = &now
	m.challenges[challengeID] = ch
	dev, ok := m.devices[deviceID]
	if !ok {
		return auth.DeviceRecord{}, auth.ErrDeviceNotFound
	}
	m.sessions[session.ID] = session
	return dev, nil
}

func (m *memAuthStore) RotateRefreshSession(_ context.Context, oldHash, newHash string, now, newExpiresAt time.Time) (auth.SessionRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for id, s := range m.sessions {
		if s.RefreshTokenHash == oldHash {
			if s.RevokedAt != nil || !s.ExpiresAt.After(now) {
				return auth.SessionRecord{}, auth.ErrSessionInvalid
			}
			s.RefreshTokenHash = newHash
			s.ExpiresAt = newExpiresAt
			s.LastUsedAt = now
			m.sessions[id] = s
			return s, nil
		}
	}
	return auth.SessionRecord{}, auth.ErrSessionInvalid
}

func (m *memAuthStore) RevokeSession(_ context.Context, sessionID string, now time.Time) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if s, ok := m.sessions[sessionID]; ok {
		s.RevokedAt = &now
		m.sessions[sessionID] = s
	}
	return nil
}

type memPairingStore struct {
	mu       sync.Mutex
	pairings map[string]pairing.PairingRecord
}

func newMemPairingStore() *memPairingStore {
	return &memPairingStore{pairings: make(map[string]pairing.PairingRecord)}
}

func (m *memPairingStore) GetCurrentForUser(_ context.Context, userID string, now time.Time) (*pairing.PairingRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for _, p := range m.pairings {
		if p.Status == "active" && (p.UserAID == userID || (p.UserBID != nil && *p.UserBID == userID)) {
			cp := p
			return &cp, nil
		}
	}
	for _, p := range m.pairings {
		if p.Status == "pending" && p.UserAID == userID && p.ExpiresAt.After(now) {
			cp := p
			return &cp, nil
		}
	}
	return nil, nil
}

func (m *memPairingStore) CreateInvite(_ context.Context, userID string, now, expiresAt time.Time) (pairing.PairingRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for id, p := range m.pairings {
		if p.Status == "active" && (p.UserAID == userID || (p.UserBID != nil && *p.UserBID == userID)) {
			return pairing.PairingRecord{}, pairing.ErrAlreadyPaired
		}
		if p.Status == "pending" && p.UserAID == userID {
			p.Status = "dissolved"
			p.DissolvedAt = &now
			m.pairings[id] = p
		}
	}
	id, _ := auth.NewUUIDv4()
	code, _ := pairing.GenerateInviteCode(8)
	rec := pairing.PairingRecord{
		ID:         id,
		UserAID:    userID,
		InviteCode: code,
		Status:     "pending",
		ExpiresAt:  expiresAt,
		CreatedAt:  now,
	}
	m.pairings[id] = rec
	return rec, nil
}

func (m *memPairingStore) JoinInvite(_ context.Context, userID, inviteCode string, now time.Time) (pairing.PairingRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	norm := pairing.NormalizeInviteCode(inviteCode)
	for _, p := range m.pairings {
		if p.Status == "active" && (p.UserAID == userID || (p.UserBID != nil && *p.UserBID == userID)) {
			return pairing.PairingRecord{}, pairing.ErrAlreadyPaired
		}
	}
	for id, p := range m.pairings {
		if p.InviteCode == norm && p.Status == "pending" {
			if !p.ExpiresAt.After(now) {
				return pairing.PairingRecord{}, pairing.ErrInviteNotFound
			}
			if p.UserAID == userID {
				return pairing.PairingRecord{}, pairing.ErrCannotJoinSelf
			}
			p.UserBID = &userID
			p.Status = "active"
			p.PairedAt = &now
			m.pairings[id] = p
			return p, nil
		}
	}
	return pairing.PairingRecord{}, pairing.ErrInviteNotFound
}

func (m *memPairingStore) DissolveForUser(_ context.Context, userID string, now time.Time) (pairing.PairingRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for id, p := range m.pairings {
		if (p.Status == "active" || p.Status == "pending") && (p.UserAID == userID || (p.UserBID != nil && *p.UserBID == userID)) {
			p.Status = "dissolved"
			p.DissolvedAt = &now
			m.pairings[id] = p
			return p, nil
		}
	}
	return pairing.PairingRecord{}, pairing.ErrNoActivePairing
}

func newPhase3TestRouter() http.Handler {
	cfg := config.Default()
	cfg.Environment = "test"
	logger := slog.New(slog.NewJSONHandler(io.Discard, nil))
	h := health.NewHandler("luminous", stubChecker{}, logger)
	v := version.NewHandler("luminous", "0.1.0", NowUTC)
	tokens := auth.NewTokenManager("test-secret-key-32-chars-minimum!", 15*time.Minute, NowUTC)
	authHandler := auth.NewHandler(newMemAuthStore(), tokens, 30*24*time.Hour, 5*time.Minute, NowUTC)
	pairingHandler := pairing.NewHandler(newMemPairingStore(), 24*time.Hour, NowUTC)
	return NewRouter(cfg, logger, h, v, authHandler, pairingHandler, nil, nil, nil, nil, nil, tokens)
}

func doJSON(t *testing.T, router http.Handler, method, path string, body any, bearer string) (int, map[string]any) {
	t.Helper()
	var reader io.Reader
	if body != nil {
		raw, err := json.Marshal(body)
		if err != nil {
			t.Fatalf("marshal body: %v", err)
		}
		reader = bytes.NewReader(raw)
	}
	req := httptest.NewRequest(method, path, reader)
	req.Header.Set("Content-Type", "application/json")
	if bearer != "" {
		req.Header.Set("Authorization", "Bearer "+bearer)
	}
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	var out map[string]any
	_ = json.Unmarshal(rec.Body.Bytes(), &out)
	return rec.Code, out
}

func TestPhase3AuthAndPairingFlow(t *testing.T) {
	router := newPhase3TestRouter()

	// Unauthenticated pairing access must be rejected with 401
	code, _ := doJSON(t, router, http.MethodGet, "/api/v1/pairing/status", nil, "")
	if code != http.StatusUnauthorized {
		t.Fatalf("expected 401 without bearer token, got %d", code)
	}

	// Generate P-256 keypairs for User A (iOS) and User B (Android)
	privA, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	spkiA, _ := x509.MarshalPKIXPublicKey(&privA.PublicKey)
	pubA := base64.StdEncoding.EncodeToString(spkiA)

	privB, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	spkiB, _ := x509.MarshalPKIXPublicKey(&privB.PublicKey)
	pubB := base64.StdEncoding.EncodeToString(spkiB)

	// Register User A
	code, resA := doJSON(t, router, http.MethodPost, "/api/v1/auth/register", map[string]string{
		"platform":        "ios",
		"deviceName":      "iPhone 17",
		"devicePublicKey": pubA,
	}, "")
	if code != http.StatusCreated {
		t.Fatalf("register A status=%d, body=%v", code, resA)
	}
	dataA := resA["data"].(map[string]any)
	tokenA := dataA["accessToken"].(string)
	refreshA := dataA["refreshToken"].(string)
	deviceA := dataA["deviceId"].(string)

	// Challenge + Verify User A
	code, chRes := doJSON(t, router, http.MethodPost, "/api/v1/auth/challenge", map[string]string{"deviceId": deviceA}, "")
	if code != http.StatusOK {
		t.Fatalf("challenge status=%d", code)
	}
	chData := chRes["data"].(map[string]any)
	nonce := chData["nonce"].(string)
	digest := sha256.Sum256([]byte(nonce))
	sigBytes, _ := ecdsa.SignASN1(rand.Reader, privA, digest[:])
	code, verRes := doJSON(t, router, http.MethodPost, "/api/v1/auth/verify", map[string]string{
		"deviceId":    deviceA,
		"challengeId": chData["challengeId"].(string),
		"nonce":       nonce,
		"signature":   base64.StdEncoding.EncodeToString(sigBytes),
	}, "")
	if code != http.StatusOK {
		t.Fatalf("verify status=%d, body=%v", code, verRes)
	}

	// Refresh rotation
	code, refRes := doJSON(t, router, http.MethodPost, "/api/v1/auth/refresh", map[string]string{"refreshToken": refreshA}, "")
	if code != http.StatusOK {
		t.Fatalf("refresh status=%d, body=%v", code, refRes)
	}
	// Old refresh token reuse must fail
	code, _ = doJSON(t, router, http.MethodPost, "/api/v1/auth/refresh", map[string]string{"refreshToken": refreshA}, "")
	if code != http.StatusUnauthorized {
		t.Fatalf("expected reused refresh token to fail with 401, got %d", code)
	}

	// Register User B
	code, resB := doJSON(t, router, http.MethodPost, "/api/v1/auth/register", map[string]string{
		"platform":        "android",
		"deviceName":      "Pixel",
		"devicePublicKey": pubB,
	}, "")
	if code != http.StatusCreated {
		t.Fatalf("register B status=%d", code)
	}
	tokenB := resB["data"].(map[string]any)["accessToken"].(string)

	// User A creates invite
	code, invRes := doJSON(t, router, http.MethodPost, "/api/v1/pairing/invite", nil, tokenA)
	if code != http.StatusCreated {
		t.Fatalf("invite status=%d, body=%v", code, invRes)
	}
	inviteCode := invRes["data"].(map[string]any)["inviteCode"].(string)

	// Self-join must fail
	code, _ = doJSON(t, router, http.MethodPost, "/api/v1/pairing/join", map[string]string{"inviteCode": inviteCode}, tokenA)
	if code != http.StatusBadRequest {
		t.Fatalf("expected self-join 400, got %d", code)
	}

	// User B joins
	code, joinRes := doJSON(t, router, http.MethodPost, "/api/v1/pairing/join", map[string]string{"inviteCode": inviteCode}, tokenB)
	if code != http.StatusOK {
		t.Fatalf("join status=%d, body=%v", code, joinRes)
	}
	if joinRes["data"].(map[string]any)["status"] != "active" {
		t.Fatalf("expected active status, got %v", joinRes["data"])
	}

	// Status for User A shows active with partner
	code, statusRes := doJSON(t, router, http.MethodGet, "/api/v1/pairing/status", nil, tokenA)
	if code != http.StatusOK || statusRes["data"].(map[string]any)["status"] != "active" {
		t.Fatalf("expected active pairing status, got code=%d body=%v", code, statusRes)
	}

	// Dissolve pairing
	code, disRes := doJSON(t, router, http.MethodPost, "/api/v1/pairing/dissolve", nil, tokenB)
	if code != http.StatusOK || disRes["data"].(map[string]any)["status"] != "dissolved" {
		t.Fatalf("expected dissolved status, got code=%d body=%v", code, disRes)
	}
}
