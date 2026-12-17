package httpserver

import (
	"context"
	"io"
	"log/slog"
	"net/http"
	"testing"
	"time"

	"github.com/luminous-photo/luminous/server/internal/auth"
	"github.com/luminous-photo/luminous/server/internal/config"
	"github.com/luminous-photo/luminous/server/internal/health"
	"github.com/luminous-photo/luminous/server/internal/session"
	"github.com/luminous-photo/luminous/server/internal/version"
)

func TestTogetherShutterOpIdempotencyAndStaleResetGuard(t *testing.T) {
	cfg := config.Default()
	cfg.Environment = "test"
	nowVar := time.Date(2026, 12, 17, 10, 0, 0, 0, time.UTC)
	nowFn := func() time.Time { return nowVar }
	logger := slog.New(slog.NewJSONHandler(io.Discard, nil))
	tokens := auth.NewTokenManager("test-secret-key-32-chars-minimum!", 15*time.Minute, nowFn)
	const (
		pairingID = "pair-p0-1"
		userA     = "user-a"
		userB     = "user-b"
	)
	authStore := newMemAuthStore()
	pairingStore := newMemPairingStore()
	sessionStore := newMemSessionStore(pairingStore)
	togetherSvc := session.NewTogetherService(nowFn)
	sessionHandler := session.NewHandler(sessionStore, nowFn)
	sessionHandler.Together = session.NewTogetherHandler(togetherSvc, func(_ context.Context, userID string) (string, string, string, bool) {
		if userID == userA || userID == userB {
			return pairingID, userA, userB, true
		}
		return "", "", "", false
	})

	router := NewRouter(
		cfg, logger,
		health.NewHandler("luminous", stubChecker{}, logger),
		version.NewHandler("luminous", "0.1.0", nowFn),
		auth.NewHandler(authStore, tokens, 30*24*time.Hour, 5*time.Minute, nowFn),
		nil,
		sessionHandler,
		nil,
		nil, nil, nil, tokens,
	)

	tokenA, _, _ := tokens.IssueAccessToken(userA, "dev-a", "ios")

	code, ctxRes := doJSON(t, router, http.MethodGet, "/api/v1/sessions/together/context?date=2026-12-17&timezone=Asia/Shanghai&format=halfFrame", nil, tokenA)
	if code != http.StatusOK {
		t.Fatalf("context status=%d", code)
	}
	sesData := ctxRes["data"].(map[string]any)
	sessionID := sesData["sessionId"].(string)
	cands := sesData["myCandidates"].([]any)
	choiceID := cands[0].(map[string]any)["promptId"].(string)
	_, _ = doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/confirm", map[string]any{
		"choiceId": choiceID, "captureFormat": "halfFrame",
	}, tokenA)

	// 1. ShootTogether with operationId is idempotent on retry
	code, shoot1 := doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/together-shoot", map[string]any{
		"captureFormat": "halfFrame", "operationId": "op-shoot-1",
	}, tokenA)
	if code != http.StatusOK {
		t.Fatalf("shoot1 status=%d", code)
	}
	revAfterShoot1 := int64(shoot1["data"].(map[string]any)["revision"].(float64))

	code, shootRetry := doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/together-shoot", map[string]any{
		"captureFormat": "halfFrame", "operationId": "op-shoot-1",
	}, tokenA)
	if code != http.StatusOK {
		t.Fatalf("idempotent shoot retry expected 200, got %d", code)
	}
	if int64(shootRetry["data"].(map[string]any)["revision"].(float64)) != revAfterShoot1 {
		t.Fatalf("idempotent shoot retry must not bump revision")
	}

	// Different operationId must fail 409 already_shot
	code, _ = doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/together-shoot", map[string]any{
		"captureFormat": "halfFrame", "operationId": "op-shoot-different",
	}, tokenA)
	if code != http.StatusConflict {
		t.Fatalf("duplicate shoot with different operationId expected 409, got %d", code)
	}

	// 2. ResetTogetherShutter is idempotent and does not bump revision on second call
	code, reset1 := doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/together-reset-shutter", map[string]any{
		"operationId": "op-reset-1", "expectedRevision": revAfterShoot1,
	}, tokenA)
	if code != http.StatusOK {
		t.Fatalf("reset1 status=%d", code)
	}
	revAfterReset1 := int64(reset1["data"].(map[string]any)["revision"].(float64))

	code, reset2 := doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/together-reset-shutter", map[string]any{
		"operationId": "op-reset-1", "expectedRevision": revAfterShoot1,
	}, tokenA)
	if code != http.StatusOK {
		t.Fatalf("idempotent reset2 expected 200, got %d", code)
	}
	if int64(reset2["data"].(map[string]any)["revision"].(float64)) != revAfterReset1 {
		t.Fatalf("idempotent reset2 must not bump revision")
	}

	// 3. Re-shoot with new operationId, then send stale reset (old expectedRevision) -> must fail 409
	code, _ = doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/together-shoot", map[string]any{
		"captureFormat": "halfFrame", "operationId": "op-shoot-2",
	}, tokenA)
	if code != http.StatusOK {
		t.Fatalf("shoot2 status=%d", code)
	}
	code, _ = doJSON(t, router, http.MethodPost, "/api/v1/sessions/"+sessionID+"/together-reset-shutter", map[string]any{
		"operationId": "op-reset-old", "expectedRevision": revAfterShoot1,
	}, tokenA)
	if code != http.StatusConflict {
		t.Fatalf("stale reset request expected 409, got %d", code)
	}
}
