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
	"sync/atomic"
	"testing"
	"time"

	"github.com/luminous-photo/luminous/server/internal/auth"
	"github.com/luminous-photo/luminous/server/internal/config"
	"github.com/luminous-photo/luminous/server/internal/health"
	"github.com/luminous-photo/luminous/server/internal/session"
	"github.com/luminous-photo/luminous/server/internal/version"
)

func TestSessionWindowDSTLeapYearAndBoundaries(t *testing.T) {
	// Spring forward (23h day) in America/New_York
	s1, e1, err := session.ComputeSessionWindow("2026-03-08", "America/New_York")
	if err != nil {
		t.Fatalf("spring forward: %v", err)
	}
	if e1.Sub(s1) != 23*time.Hour {
		t.Fatalf("expected 23h DST window, got %v", e1.Sub(s1))
	}

	// Fall back (25h day) in America/New_York
	s2, e2, err := session.ComputeSessionWindow("2026-11-01", "America/New_York")
	if err != nil {
		t.Fatalf("fall back: %v", err)
	}
	if e2.Sub(s2) != 25*time.Hour {
		t.Fatalf("expected 25h DST window, got %v", e2.Sub(s2))
	}

	// Leap day 2028-02-29 -> 2028-03-01
	s3, e3, err := session.ComputeSessionWindow("2028-02-29", "Asia/Shanghai")
	if err != nil {
		t.Fatalf("leap day: %v", err)
	}
	if e3.Sub(s3) != 24*time.Hour {
		t.Fatalf("expected 24h leap day, got %v", e3.Sub(s3))
	}

	// Left-closed [startsAt, expiresAt)
	if !session.IsInSessionWindow(s3, s3, e3) {
		t.Fatal("expected startsAt to be inside left-closed window")
	}
	if session.IsInSessionWindow(e3, s3, e3) {
		t.Fatal("expected expiresAt to be outside right-open window")
	}
}

func TestPhase9TogetherSelectionConcurrencyRotationAndZeroLeak(t *testing.T) {
	now := time.Date(2026, 12, 16, 10, 0, 0, 0, time.UTC)
	nowFn := func() time.Time { return now }

	cfg := config.Default()
	cfg.Environment = "development"
	logger := slog.New(slog.NewJSONHandler(io.Discard, nil))
	tokenMgr := auth.NewTokenManager("test-secret-0123456789abcdef0123456789", 24*time.Hour, nowFn)

	sessionHandler := session.NewHandler(newMemSessionStore(newMemPairingStore()), nowFn)
	togetherSvc := session.NewTogetherService(nowFn)
	const (
		pairingID = "pair-001"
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

	// 1. Cadence two-sided confirmation: unconfirmed change does NOT apply
	code, res := doReq(http.MethodPost, "/api/v1/together/cadence", tokA, map[string]any{"cadenceMode": "daily"})
	if code != http.StatusOK {
		t.Fatalf("propose cadence: %d", code)
	}
	data := res["data"].(map[string]any)
	if data["cadenceMode"] != "occasional" || data["pendingCadenceMode"] != "daily" {
		t.Fatalf("expected occasional with pending daily, got %v", data)
	}
	code, res = doReq(http.MethodPost, "/api/v1/together/cadence", tokB, map[string]any{"cadenceMode": "daily", "confirm": true})
	if code != http.StatusOK || res["data"].(map[string]any)["cadenceMode"] != "daily" {
		t.Fatalf("expected confirmed daily cadence, got %d %v", code, res)
	}

	// 2. pickForPartner rejected for single (samePrompt)
	code, _ = doReq(http.MethodPost, "/api/v1/sessions/together", tokA, map[string]any{
		"sessionDate": "2026-12-16", "timezone": "Asia/Shanghai", "captureFormat": "single", "selectionMode": "pickForPartner",
	})
	if code != http.StatusBadRequest {
		t.Fatalf("expected 400 for pickForPartner on single, got %d", code)
	}

	// 3. Create pickForPartner on halfFrame + cancel + re-invite preserves same seed/candidates
	code, created := doReq(http.MethodPost, "/api/v1/sessions/together", tokA, map[string]any{
		"sessionDate": "2026-12-16", "timezone": "Asia/Shanghai", "captureFormat": "halfFrame", "selectionMode": "pickForPartner",
	})
	if code != http.StatusCreated {
		t.Fatalf("expected 201, got %d %v", code, created)
	}
	s1 := created["data"].(map[string]any)
	sid1 := s1["sessionId"].(string)
	seed1 := s1["sharedSeed"]
	candsA := s1["myCandidates"].([]any)
	firstChoiceA := candsA[0].(map[string]any)["promptId"].(string)

	code, _ = doReq(http.MethodPost, "/api/v1/sessions/"+sid1+"/cancel", tokA, nil)
	if code != http.StatusOK {
		t.Fatalf("cancel failed: %d", code)
	}
	code, recreated := doReq(http.MethodPost, "/api/v1/sessions/together", tokA, map[string]any{
		"sessionDate": "2026-12-16", "timezone": "Asia/Shanghai", "captureFormat": "halfFrame", "selectionMode": "pickForPartner",
	})
	if code != http.StatusCreated || recreated["data"].(map[string]any)["sharedSeed"] != seed1 {
		t.Fatalf("expected preserved sharedSeed %v on re-create after cancel, got %v", seed1, recreated)
	}
	sid2 := recreated["data"].(map[string]any)["sessionId"].(string)

	// 4. Forged candidate rejected, A submits once (idempotent repeat, reject change), zero leak before B submits
	code, _ = doReq(http.MethodPost, "/api/v1/sessions/"+sid2+"/selection", tokA, map[string]any{"choiceId": "forged_id"})
	if code != http.StatusBadRequest {
		t.Fatalf("expected 400 for forged candidate, got %d", code)
	}
	code, selA := doReq(http.MethodPost, "/api/v1/sessions/"+sid2+"/selection", tokA, map[string]any{"choiceId": firstChoiceA})
	if code != http.StatusOK || selA["data"].(map[string]any)["myResolvedPrompt"] != nil {
		t.Fatalf("expected zero leak before lock, got %d %v", code, selA)
	}
	// Idempotent duplicate
	code, _ = doReq(http.MethodPost, "/api/v1/sessions/"+sid2+"/selection", tokA, map[string]any{"choiceId": firstChoiceA})
	if code != http.StatusOK {
		t.Fatalf("expected idempotent 200, got %d", code)
	}
	// Change rejected
	secondChoiceA := candsA[1].(map[string]any)["promptId"].(string)
	code, _ = doReq(http.MethodPost, "/api/v1/sessions/"+sid2+"/selection", tokA, map[string]any{"choiceId": secondChoiceA})
	if code != http.StatusConflict {
		t.Fatalf("expected 409 on changing submitted selection, got %d", code)
	}

	// B fetches session & submits -> swapped with From L. / From R.
	_, viewB := doReq(http.MethodPost, "/api/v1/sessions/together", tokB, map[string]any{
		"sessionDate": "2026-12-16", "timezone": "Asia/Shanghai", "captureFormat": "halfFrame", "selectionMode": "pickForPartner",
	})
	candsB := viewB["data"].(map[string]any)["myCandidates"].([]any)
	firstChoiceB := candsB[0].(map[string]any)["promptId"].(string)
	code, lockedB := doReq(http.MethodPost, "/api/v1/sessions/"+sid2+"/selection", tokB, map[string]any{"choiceId": firstChoiceB})
	if code != http.StatusOK {
		t.Fatalf("B selection failed: %d", code)
	}
	resolvedB := lockedB["data"].(map[string]any)["myResolvedPrompt"].(map[string]any)
	if resolvedB["promptId"] != firstChoiceA || resolvedB["fromLabel"] != "From L." {
		t.Fatalf("expected B to receive A's choice with From L., got %v", resolvedB)
	}

	// 5. 10 concurrent shoot requests for User A -> only 1 succeeds!
	var wg sync.WaitGroup
	var okCount atomic.Int32
	for i := 0; i < 10; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			c, _ := doReq(http.MethodPost, "/api/v1/sessions/"+sid2+"/together-shoot", tokA, nil)
			if c == http.StatusOK {
				okCount.Add(1)
			}
		}()
	}
	wg.Wait()
	if okCount.Load() != 1 {
		t.Fatalf("expected exactly 1 successful concurrent shoot, got %d", okCount.Load())
	}

	// 6. Strict Same Prompt (single) threeChoice conflict & deciderTurn rotation ONLY after completion
	code, singleSess := doReq(http.MethodPost, "/api/v1/sessions/together", tokA, map[string]any{
		"sessionDate": "2026-12-17", "timezone": "Asia/Shanghai", "captureFormat": "single", "selectionMode": "threeChoice",
	})
	if code != http.StatusCreated {
		t.Fatalf("expected 201 for next day single threeChoice, got %d", code)
	}
	sid3 := singleSess["data"].(map[string]any)["sessionId"].(string)
	sc := singleSess["data"].(map[string]any)["myCandidates"].([]any)
	c0 := sc[0].(map[string]any)["promptId"].(string)
	c1 := sc[1].(map[string]any)["promptId"].(string)
	_, _ = doReq(http.MethodPost, "/api/v1/sessions/"+sid3+"/selection", tokA, map[string]any{"choiceId": c0})
	_, conflictLocked := doReq(http.MethodPost, "/api/v1/sessions/"+sid3+"/selection", tokB, map[string]any{"choiceId": c1})
	cd := conflictLocked["data"].(map[string]any)
	if cd["conflictResolvedBy"] != "A" || cd["deciderTurn"] != "A" {
		t.Fatalf("expected conflict resolved by A and deciderTurn still A before completion, got %v", cd)
	}
	now = time.Date(2026, 12, 16, 17, 0, 0, 0, time.UTC)
	_, _ = doReq(http.MethodPost, "/api/v1/sessions/"+sid3+"/together-shoot", tokA, nil)
	_, afterB := doReq(http.MethodPost, "/api/v1/sessions/"+sid3+"/together-shoot", tokB, nil)
	if afterB["data"].(map[string]any)["deciderTurn"] != "B" {
		t.Fatalf("expected deciderTurn rotated to B after conflicted completion, got %v", afterB["data"])
	}
}
