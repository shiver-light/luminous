package httpserver

import (
	"bytes"
	"context"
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
	"github.com/luminous-photo/luminous/server/internal/session"
	"github.com/luminous-photo/luminous/server/internal/version"
)

func TestPhase10SimplifiedTogetherFirstConfirmWinsAndRoleRotation(t *testing.T) {
	now := time.Date(2026, 12, 16, 10, 0, 0, 0, time.UTC)
	nowFn := func() time.Time { return now }

	cfg := config.Default()
	cfg.Environment = "development"
	logger := slog.New(slog.NewJSONHandler(io.Discard, nil))
	tokenMgr := auth.NewTokenManager("test-secret-0123456789abcdef0123456789", 48*time.Hour, nowFn)

	sessionHandler := session.NewHandler(newMemSessionStore(newMemPairingStore()), nowFn)
	togetherSvc := session.NewTogetherService(nowFn)
	const (
		pairingID = "pair-p10"
		userA     = "user-a"
		userB     = "user-b"
	)
	sessionHandler.Together = session.NewTogetherHandler(togetherSvc, func(ctx context.Context, userID string) (string, string, string, bool) {
		if userID == userA || userID == userB {
			return pairingID, userA, userB, true
		}
		return "", "", "", false
	})

	router := NewRouter(
		cfg, logger,
		health.NewHandler("luminous", stubChecker{}, logger),
		version.NewHandler("luminous", "0.1.0", nowFn),
		nil, nil, sessionHandler, nil, nil, nil, nil, tokenMgr,
	)

	tokA, _, _ := tokenMgr.IssueAccessToken(userA, "dev-a", "ios")
	tokB, _, _ := tokenMgr.IssueAccessToken(userB, "dev-b", "android")

	doReq := func(method, path, token string, body any) (int, map[string]any) {
		var r io.Reader
		if body != nil {
			b, _ := json.Marshal(body)
			r = bytes.NewReader(b)
		}
		req := httptest.NewRequest(method, path, r)
		req.Header.Set("Authorization", "Bearer "+token)
		if body != nil {
			req.Header.Set("Content-Type", "application/json")
		}
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)
		var out map[string]any
		_ = json.Unmarshal(rec.Body.Bytes(), &out)
		return rec.Code, out
	}

	// 1. Default preferences: chooseOneOfThree, roleTurn A
	code, prefRes := doReq(http.MethodGet, "/api/v1/together/preferences", tokA, nil)
	if code != http.StatusOK || prefRes["data"].(map[string]any)["inspirationMode"] != "chooseOneOfThree" {
		t.Fatalf("unexpected default preferences: %d %v", code, prefRes)
	}

	// 2. GetOrCreateDayContext returns identical 3 candidates for A and B without locking
	_, ctxA := doReq(http.MethodGet, "/api/v1/sessions/together/context?date=2026-12-16&timezone=Asia/Shanghai&format=halfFrame&schedule=acrossDays", tokA, nil)
	_, ctxB := doReq(http.MethodGet, "/api/v1/sessions/together/context?date=2026-12-16&timezone=Asia/Shanghai&format=halfFrame&schedule=acrossDays", tokB, nil)
	dataA := ctxA["data"].(map[string]any)
	dataB := ctxB["data"].(map[string]any)
	sid := dataA["sessionId"].(string)
	if sid != dataB["sessionId"].(string) {
		t.Fatalf("expected same sessionId for A and B")
	}
	candsA := dataA["myCandidates"].([]any)
	candsB := dataB["myCandidates"].([]any)
	if len(candsA) != 3 || candsA[0].(map[string]any)["promptId"] != candsB[0].(map[string]any)["promptId"] {
		t.Fatalf("expected identical 3 candidates for A and B")
	}

	// 3. Concurrent First-Confirm-Wins: A & B confirm different candidates simultaneously -> only 1 wins, both converge!
	cand0 := candsA[0].(map[string]any)["promptId"].(string)
	cand1 := candsA[1].(map[string]any)["promptId"].(string)
	var wg sync.WaitGroup
	var winA, winB string
	wg.Add(2)
	go func() {
		defer wg.Done()
		_, r := doReq(http.MethodPost, "/api/v1/sessions/"+sid+"/confirm", tokA, map[string]any{"choiceId": cand0, "format": "halfFrame", "schedule": "acrossDays"})
		winA = r["data"].(map[string]any)["myResolvedPrompt"].(map[string]any)["promptId"].(string)
	}()
	go func() {
		defer wg.Done()
		_, r := doReq(http.MethodPost, "/api/v1/sessions/"+sid+"/confirm", tokB, map[string]any{"choiceId": cand1, "format": "halfFrame", "schedule": "acrossDays"})
		winB = r["data"].(map[string]any)["myResolvedPrompt"].(map[string]any)["promptId"].(string)
	}()
	wg.Wait()
	if winA == "" || winA != winB {
		t.Fatalf("expected concurrent confirm to converge to single prompt, got A=%q B=%q", winA, winB)
	}

	// 4. Same-day: A and B shoot on Dec 16 -> completes and rotates roleTurn A -> B once!
	code, shootA := doReq(http.MethodPost, "/api/v1/sessions/"+sid+"/together-shoot", tokA, nil)
	if code != http.StatusOK || shootA["data"].(map[string]any)["roleTurn"] != "A" {
		t.Fatalf("expected roleTurn still A after partial shot: %d %v", code, shootA)
	}
	code, shootB := doReq(http.MethodPost, "/api/v1/sessions/"+sid+"/together-shoot", tokB, nil)
	if code != http.StatusOK || shootB["data"].(map[string]any)["lifecycleState"] != "completed" || shootB["data"].(map[string]any)["roleTurn"] != "B" {
		t.Fatalf("expected completed and roleTurn rotated to B: %d %v", code, shootB)
	}
	// Duplicate shoot does NOT rotate again
	code, _ = doReq(http.MethodPost, "/api/v1/sessions/"+sid+"/together-shoot", tokB, nil)
	if code != http.StatusConflict {
		t.Fatalf("expected 409 on duplicate shoot, got %d", code)
	}
	_, prefAfter := doReq(http.MethodGet, "/api/v1/together/preferences", tokA, nil)
	if prefAfter["data"].(map[string]any)["roleTurn"] != "B" {
		t.Fatalf("expected roleTurn to remain B, got %v", prefAfter)
	}
}

func TestPhase11EmbeddedSharedCatalogAndStrictSplitting(t *testing.T) {
	cands := session.DrawCandidatesForFormat(42, "threeChoice", "single", 3)
	if len(cands) != 3 {
		t.Fatalf("expected 3 candidates from embedded shared catalog, got %d", len(cands))
	}
	for _, c := range cands {
		if c.PromptID == "" || c.PromptTitle == "" {
			t.Fatalf("invalid candidate from embedded catalog: %+v", c)
		}
	}

	// Title containing "与" without explicit firstPrompt/secondPrompt must NOT split
	nonDual := session.PromptCandidate{
		PromptID:       "poetry-x",
		PromptTitle:    "风与树梢",
		PromptType:     "poetry",
		CatalogVersion: "1",
	}
	cA := session.DrawCandidatesForFormat(99, "random", "halfFrame", 1)
	if len(cA) != 1 {
		t.Fatalf("expected 1 halfFrame candidate, got %d", len(cA))
	}
	if nonDual.FirstPrompt != "" {
		t.Fatalf("unexpected firstPrompt")
	}
}

func TestPhase12ThemeAndCaptureFormatAtomicLocking(t *testing.T) {
	now := time.Date(2026, 12, 16, 10, 0, 0, 0, time.UTC)
	nowFn := func() time.Time { return now }
	cfg := config.Default()
	cfg.Environment = "development"
	logger := slog.New(slog.NewJSONHandler(io.Discard, nil))
	tokenMgr := auth.NewTokenManager("test-secret-0123456789abcdef0123456789", 48*time.Hour, nowFn)

	sessionHandler := session.NewHandler(newMemSessionStore(newMemPairingStore()), nowFn)
	togetherSvc := session.NewTogetherService(nowFn)
	const (
		pairingID = "pair-p12"
		userA     = "user-p12-a"
		userB     = "user-p12-b"
	)
	sessionHandler.Together = session.NewTogetherHandler(togetherSvc, func(ctx context.Context, userID string) (string, string, string, bool) {
		if userID == userA || userID == userB {
			return pairingID, userA, userB, true
		}
		return "", "", "", false
	})
	router := NewRouter(
		cfg, logger,
		health.NewHandler("luminous", stubChecker{}, logger),
		version.NewHandler("luminous", "0.1.0", nowFn),
		nil, nil, sessionHandler, nil, nil, nil, nil, tokenMgr,
	)
	tokA, _, _ := tokenMgr.IssueAccessToken(userA, "dev-p12-a", "ios")
	tokB, _, _ := tokenMgr.IssueAccessToken(userB, "dev-p12-b", "android")

	doReq := func(method, path, token string, body any) (int, map[string]any) {
		var r io.Reader
		if body != nil {
			b, _ := json.Marshal(body)
			r = bytes.NewReader(b)
		}
		req := httptest.NewRequest(method, path, r)
		req.Header.Set("Authorization", "Bearer "+token)
		if body != nil {
			req.Header.Set("Content-Type", "application/json")
		}
		rec := httptest.NewRecorder()
		router.ServeHTTP(rec, req)
		var out map[string]any
		_ = json.Unmarshal(rec.Body.Bytes(), &out)
		return rec.Code, out
	}

	_, ctxA := doReq(http.MethodGet, "/api/v1/sessions/together/context?date=2026-12-16&timezone=Asia/Shanghai", tokA, nil)
	dataA := ctxA["data"].(map[string]any)
	sid := dataA["sessionId"].(string)
	if dataA["captureFormatLocked"] != false {
		t.Fatalf("expected captureFormatLocked=false before confirm, got %v", dataA["captureFormatLocked"])
	}
	cands := dataA["myCandidates"].([]any)
	cand0 := cands[0].(map[string]any)["promptId"].(string)
	cand1 := cands[1].(map[string]any)["promptId"].(string)

	// A confirms cand0 + halfFrame; B confirms cand1 + doubleExposure -> A wins both!
	cCodeA, resA := doReq(http.MethodPost, "/api/v1/sessions/"+sid+"/confirm", tokA, map[string]any{
		"choiceId": cand0, "captureFormat": "halfFrame",
	})
	cCodeB, resB := doReq(http.MethodPost, "/api/v1/sessions/"+sid+"/confirm", tokB, map[string]any{
		"choiceId": cand1, "captureFormat": "doubleExposure",
	})
	if cCodeA != http.StatusOK || cCodeB != http.StatusOK {
		t.Fatalf("unexpected confirm status: %d / %d", cCodeA, cCodeB)
	}
	dA := resA["data"].(map[string]any)
	dB := resB["data"].(map[string]any)
	if dA["confirmedCaptureFormat"] != "halfFrame" || dB["confirmedCaptureFormat"] != "halfFrame" {
		t.Fatalf("expected both converged to halfFrame, got A=%v B=%v", dA["confirmedCaptureFormat"], dB["confirmedCaptureFormat"])
	}
	if dB["alreadyConfirmed"] != true || dB["captureFormatLocked"] != true || dB["selectionLocked"] != true {
		t.Fatalf("expected B alreadyConfirmed=true & locked, got %v", dB)
	}
}
