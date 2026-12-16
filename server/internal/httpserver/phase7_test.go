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
	"github.com/luminous-photo/luminous/server/internal/extendedplay"
	"github.com/luminous-photo/luminous/server/internal/health"
	"github.com/luminous-photo/luminous/server/internal/pairing"
	"github.com/luminous-photo/luminous/server/internal/version"
)

type memPlayStore struct {
	mu        sync.Mutex
	sessions  *memSessionStore
	exchanges map[string]extendedplay.FilmExchangeRecord
	moments   map[string]extendedplay.SameMomentRecord
	boxes     map[string]extendedplay.PaperBoxRecord
	letters   []extendedplay.DelayedLetterRecord
}

func newMemPlayStore(s *memSessionStore) *memPlayStore {
	return &memPlayStore{
		sessions:  s,
		exchanges: make(map[string]extendedplay.FilmExchangeRecord),
		moments:   make(map[string]extendedplay.SameMomentRecord),
		boxes:     make(map[string]extendedplay.PaperBoxRecord),
	}
}

func (m *memPlayStore) CreateFilmExchange(_ context.Context, userID, filmStockID string, photoID *string, now, expiresAt time.Time) (extendedplay.FilmExchangeRecord, error) {
	p, ok := m.sessions.activePairingFor(userID)
	if !ok || p.UserBID == nil {
		return extendedplay.FilmExchangeRecord{}, extendedplay.ErrNoActivePairing
	}
	partnerID := p.UserAID
	if p.UserAID == userID {
		partnerID = *p.UserBID
	}
	id, _ := auth.NewUUIDv4()
	rec := extendedplay.FilmExchangeRecord{
		ID: id, PairingID: p.ID, InitiatorUserID: userID, RecipientUserID: partnerID,
		InitiatorPhotoID: photoID, FilmStockID: filmStockID, Status: "offered", ExpiresAt: expiresAt, CreatedAt: now,
	}
	m.mu.Lock()
	m.exchanges[id] = rec
	m.mu.Unlock()
	return rec, nil
}

func (m *memPlayStore) AcceptFilmExchange(_ context.Context, exchangeID, userID string, recipientPhotoID *string, now time.Time) (extendedplay.FilmExchangeRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	rec, ok := m.exchanges[exchangeID]
	if !ok || rec.RecipientUserID != userID {
		return extendedplay.FilmExchangeRecord{}, extendedplay.ErrNotFound
	}
	if rec.Status != "offered" || !rec.ExpiresAt.After(now) {
		return extendedplay.FilmExchangeRecord{}, extendedplay.ErrConflict
	}
	rec.RecipientPhotoID = recipientPhotoID
	rec.Status = "accepted"
	rec.AcceptedAt = &now
	m.exchanges[exchangeID] = rec
	return rec, nil
}

func (m *memPlayStore) CreateSameMoment(_ context.Context, userID, promptTitle string, now, expiresAt time.Time) (extendedplay.SameMomentRecord, error) {
	p, ok := m.sessions.activePairingFor(userID)
	if !ok || p.UserBID == nil {
		return extendedplay.SameMomentRecord{}, extendedplay.ErrNoActivePairing
	}
	id, _ := auth.NewUUIDv4()
	rec := extendedplay.SameMomentRecord{
		ID: id, PairingID: p.ID, InitiatorUserID: userID, UserAID: p.UserAID, UserBID: *p.UserBID,
		PromptTitle: promptTitle, Status: "open", ExpiresAt: expiresAt, CreatedAt: now,
	}
	if userID == p.UserAID {
		rec.UserAJoinedAt = &now
	} else {
		rec.UserBJoinedAt = &now
	}
	m.mu.Lock()
	m.moments[id] = rec
	m.mu.Unlock()
	return rec, nil
}

func (m *memPlayStore) RespondSameMoment(_ context.Context, momentID, userID string, now time.Time) (extendedplay.SameMomentRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	rec, ok := m.moments[momentID]
	if !ok || (rec.UserAID != userID && rec.UserBID != userID) {
		return extendedplay.SameMomentRecord{}, extendedplay.ErrNotFound
	}
	if userID == rec.UserAID && rec.UserAJoinedAt == nil {
		rec.UserAJoinedAt = &now
	} else if userID == rec.UserBID && rec.UserBJoinedAt == nil {
		rec.UserBJoinedAt = &now
	}
	if rec.UserAJoinedAt != nil && rec.UserBJoinedAt != nil {
		rec.Status = "matched"
	}
	m.moments[momentID] = rec
	return rec, nil
}

func (m *memPlayStore) CreatePaperBox(_ context.Context, userID, paperID string, totalCount int, now time.Time) (extendedplay.PaperBoxRecord, error) {
	p, ok := m.sessions.activePairingFor(userID)
	if !ok {
		return extendedplay.PaperBoxRecord{}, extendedplay.ErrNoActivePairing
	}
	id, _ := auth.NewUUIDv4()
	rec := extendedplay.PaperBoxRecord{
		ID: id, PairingID: p.ID, PaperID: paperID, TotalCount: totalCount, RemainingCount: totalCount, CreatedAt: now, UpdatedAt: now,
	}
	m.mu.Lock()
	m.boxes[id] = rec
	m.mu.Unlock()
	return rec, nil
}

func (m *memPlayStore) DrawPaperSheet(_ context.Context, boxID, userID string, now time.Time) (extendedplay.PaperBoxRecord, error) {
	p, ok := m.sessions.activePairingFor(userID)
	if !ok {
		return extendedplay.PaperBoxRecord{}, extendedplay.ErrNoActivePairing
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	rec, ok := m.boxes[boxID]
	if !ok || rec.PairingID != p.ID {
		return extendedplay.PaperBoxRecord{}, extendedplay.ErrNotFound
	}
	if rec.RemainingCount <= 0 {
		return extendedplay.PaperBoxRecord{}, extendedplay.ErrEmptyPaperBox
	}
	rec.RemainingCount--
	rec.UpdatedAt = now
	m.boxes[boxID] = rec
	return rec, nil
}

func (m *memPlayStore) CreateDelayedLetter(_ context.Context, userID, body string, photoID *string, deliverAt, now time.Time) (extendedplay.DelayedLetterRecord, error) {
	p, ok := m.sessions.activePairingFor(userID)
	if !ok || p.UserBID == nil {
		return extendedplay.DelayedLetterRecord{}, extendedplay.ErrNoActivePairing
	}
	partnerID := p.UserAID
	if p.UserAID == userID {
		partnerID = *p.UserBID
	}
	id, _ := auth.NewUUIDv4()
	rec := extendedplay.DelayedLetterRecord{
		ID: id, PairingID: p.ID, SenderUserID: userID, RecipientUserID: partnerID, Body: body, PhotoID: photoID, DeliverAt: deliverAt, CreatedAt: now,
	}
	m.mu.Lock()
	m.letters = append(m.letters, rec)
	m.mu.Unlock()
	return rec, nil
}

func (m *memPlayStore) ListDelayedLetters(_ context.Context, userID string) ([]extendedplay.DelayedLetterRecord, error) {
	p, ok := m.sessions.activePairingFor(userID)
	if !ok {
		return nil, extendedplay.ErrNoActivePairing
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	var out []extendedplay.DelayedLetterRecord
	for _, l := range m.letters {
		if l.PairingID == p.ID {
			out = append(out, l)
		}
	}
	return out, nil
}

func TestPhase7ExtendedPlayFlows(t *testing.T) {
	cfg := config.Default()
	cfg.Environment = "test"
	logger := slog.New(slog.NewJSONHandler(io.Discard, nil))
	h := health.NewHandler("luminous", stubChecker{}, logger)
	v := version.NewHandler("luminous", "0.1.0", NowUTC)
	tokens := auth.NewTokenManager("test-secret-key-32-chars-minimum!", 15*time.Minute, NowUTC)
	authStore := newMemAuthStore()
	pairingStore := newMemPairingStore()
	sessionStore := newMemSessionStore(pairingStore)
	playStore := newMemPlayStore(sessionStore)

	router := NewRouter(
		cfg, logger, h, v,
		auth.NewHandler(authStore, tokens, 30*24*time.Hour, 5*time.Minute, NowUTC),
		pairing.NewHandler(pairingStore, 24*time.Hour, NowUTC),
		nil, nil, nil, nil,
		extendedplay.NewHandler(playStore, NowUTC),
		tokens,
	)

	// Register & pair A & B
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

	// 1. Film exchange
	code, exRes := doJSON(t, router, http.MethodPost, "/api/v1/play/film-exchanges", map[string]string{"filmStockId": "polaroid_sx70"}, tokenA)
	if code != http.StatusCreated {
		t.Fatalf("create film exchange=%d", code)
	}
	exID := exRes["data"].(map[string]any)["exchangeId"].(string)
	code, accRes := doJSON(t, router, http.MethodPost, "/api/v1/play/film-exchanges/"+exID+"/accept", map[string]any{}, tokenB)
	if code != http.StatusOK || accRes["data"].(map[string]any)["status"] != "accepted" {
		t.Fatalf("accept film exchange failed: code=%d body=%v", code, accRes)
	}

	// 2. Same Moment
	code, momRes := doJSON(t, router, http.MethodPost, "/api/v1/play/same-moments", map[string]any{"promptTitle": "此刻的窗外", "windowSeconds": 900}, tokenA)
	if code != http.StatusCreated {
		t.Fatalf("create same moment=%d", code)
	}
	momID := momRes["data"].(map[string]any)["momentId"].(string)
	code, respRes := doJSON(t, router, http.MethodPost, "/api/v1/play/same-moments/"+momID+"/respond", nil, tokenB)
	if code != http.StatusOK || respRes["data"].(map[string]any)["status"] != "matched" {
		t.Fatalf("respond same moment failed: code=%d body=%v", code, respRes)
	}

	// 3. Shared Paper Box (1 sheet -> draw succeeds -> second draw fails 409)
	code, boxRes := doJSON(t, router, http.MethodPost, "/api/v1/play/paper-boxes", map[string]any{"paperId": "polaroid_600", "totalCount": 1}, tokenA)
	if code != http.StatusCreated {
		t.Fatalf("create paper box=%d", code)
	}
	boxID := boxRes["data"].(map[string]any)["boxId"].(string)
	code, draw1 := doJSON(t, router, http.MethodPost, "/api/v1/play/paper-boxes/"+boxID+"/draw", nil, tokenB)
	if code != http.StatusOK || draw1["data"].(map[string]any)["remainingCount"].(float64) != 0 {
		t.Fatalf("draw 1 failed: code=%d body=%v", code, draw1)
	}
	code, _ = doJSON(t, router, http.MethodPost, "/api/v1/play/paper-boxes/"+boxID+"/draw", nil, tokenA)
	if code != http.StatusConflict {
		t.Fatalf("expected 409 on empty paper box, got %d", code)
	}

	// 4. Delayed Letter (sealed for recipient before deliverAt)
	future := time.Now().UTC().Add(24 * time.Hour).Format(time.RFC3339)
	code, _ = doJSON(t, router, http.MethodPost, "/api/v1/play/delayed-letters", map[string]any{"body": "明年今日再看。", "deliverAt": future}, tokenA)
	if code != http.StatusCreated {
		t.Fatalf("create delayed letter=%d", code)
	}
	code, listB := doJSON(t, router, http.MethodGet, "/api/v1/play/delayed-letters", nil, tokenB)
	item := listB["data"].([]any)[0].(map[string]any)
	if item["status"] != "sealed" || item["body"] != nil {
		t.Fatalf("expected sealed letter with hidden body for recipient, got %v", item)
	}
}
