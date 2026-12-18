package session

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/middleware"
)

func setupTogetherTestRouter(t *testing.T) (*gin.Engine, *TogetherService, func(string) *httptest.ResponseRecorder) {
	t.Helper()
	gin.SetMode(gin.TestMode)
	fixedNow := time.Date(2026, 12, 18, 10, 0, 0, 0, time.UTC)
	svc := NewTogetherService(nil)
	svc.now = func() time.Time { return fixedNow }
	svc.pairingUsers["pair-1"] = [2]string{"user-a", "user-b"}

	h := NewTogetherHandler(svc, func(_ context.Context, uid string) (string, string, string, bool) {
		if uid == "user-a" || uid == "user-b" {
			return "pair-1", "user-a", "user-b", true
		}
		return "", "", "", false
	})

	r := gin.New()
	authMW := func(c *gin.Context) {
		uid := c.GetHeader("X-Test-User")
		if uid == "" {
			uid = "user-a"
		}
		c.Set(middleware.AuthUserIDKey, uid)
		c.Next()
	}
	v1 := r.Group("/api/v1", authMW)
	v1.GET("/sessions/together/current", h.GetCurrentTogether)
	v1.GET("/sessions/together/context", h.GetOrCreateDayContext)
	v1.POST("/sessions/:id/confirm", h.ConfirmSelectionFirstWins)
	v1.POST("/sessions/:id/together-reset-prompt", h.ResetTogetherPrompt)
	v1.POST("/sessions/:id/together-shoot", h.ShootTogether)
	v1.POST("/sessions/:id/together-reset-shutter", h.ResetTogetherShutter)

	_ = h
	return r, svc, func(string) *httptest.ResponseRecorder { return httptest.NewRecorder() }
}

func doJSONReq(r *gin.Engine, method, path, userID string, body any) (int, map[string]any) {
	var buf bytes.Buffer
	if body != nil {
		_ = json.NewEncoder(&buf).Encode(body)
	}
	req := httptest.NewRequest(method, path, &buf)
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("X-Test-User", userID)
	rec := httptest.NewRecorder()
	r.ServeHTTP(rec, req)
	var out map[string]any
	_ = json.Unmarshal(rec.Body.Bytes(), &out)
	return rec.Code, out
}

func TestTogetherCurrentReadOnlyAndRevisionLifecycle(t *testing.T) {
	r, _, _ := setupTogetherTestRouter(t)

	// 1. Current is read-only before context exists
	code, resp := doJSONReq(r, http.MethodGet, "/api/v1/sessions/together/current?date=2026-12-18", "user-a", nil)
	if code != http.StatusOK || resp["data"] != nil {
		t.Fatalf("expected nil current session before creation, got code=%d data=%v", code, resp["data"])
	}

	// 2. Create day context
	code, ctxResp := doJSONReq(r, http.MethodGet, "/api/v1/sessions/together/context?date=2026-12-18&timezone=UTC", "user-a", nil)
	if code != http.StatusOK {
		t.Fatalf("expected 200 on context, got %d", code)
	}
	data := ctxResp["data"].(map[string]any)
	sessionID := data["sessionId"].(string)
	rev1 := int64(data["revision"].(float64))
	cands := data["myCandidates"].([]any)
	firstChoiceID := cands[0].(map[string]any)["promptId"].(string)

	// 3. Partner confirms prompt -> revision increments, current returns updated state
	code, confResp := doJSONReq(r, http.MethodPost, "/api/v1/sessions/"+sessionID+"/confirm", "user-a", map[string]any{
		"choiceId":      firstChoiceID,
		"captureFormat": "halfFrame",
	})
	if code != http.StatusOK {
		t.Fatalf("confirm failed: %d", code)
	}
	rev2 := int64(confResp["data"].(map[string]any)["revision"].(float64))
	if rev2 <= rev1 {
		t.Fatalf("expected revision to increment on confirm: %d -> %d", rev1, rev2)
	}

	// Idempotent second confirm by partner does not overwrite or increment revision
	code, conf2Resp := doJSONReq(r, http.MethodPost, "/api/v1/sessions/"+sessionID+"/confirm", "user-b", map[string]any{
		"choiceId":      cands[1].(map[string]any)["promptId"].(string),
		"captureFormat": "doubleExposure",
	})
	if code != http.StatusOK {
		t.Fatalf("second confirm failed: %d", code)
	}
	conf2Data := conf2Resp["data"].(map[string]any)
	if int64(conf2Data["revision"].(float64)) != rev2 || conf2Data["alreadyConfirmed"] != true {
		t.Fatalf("expected idempotent alreadyConfirmed=true and unchanged revision=%d, got %v", rev2, conf2Data)
	}

	// 4. Shoot + idempotent replay + reset shutter
	code, shootResp := doJSONReq(r, http.MethodPost, "/api/v1/sessions/"+sessionID+"/together-shoot", "user-a", map[string]any{
		"operationId": "op-shoot-1",
	})
	if code != http.StatusOK {
		t.Fatalf("shoot failed: %d", code)
	}
	rev3 := int64(shootResp["data"].(map[string]any)["revision"].(float64))
	if rev3 <= rev2 {
		t.Fatalf("expected revision increment on shoot: %d -> %d", rev2, rev3)
	}

	code, shootReplay := doJSONReq(r, http.MethodPost, "/api/v1/sessions/"+sessionID+"/together-shoot", "user-a", map[string]any{
		"operationId": "op-shoot-1",
	})
	if code != http.StatusOK || int64(shootReplay["data"].(map[string]any)["revision"].(float64)) != rev3 {
		t.Fatalf("idempotent shoot replay should not increment revision")
	}

	code, resetShutterResp := doJSONReq(r, http.MethodPost, "/api/v1/sessions/"+sessionID+"/together-reset-shutter", "user-a", map[string]any{
		"expectedRevision": rev3,
	})
	if code != http.StatusOK {
		t.Fatalf("reset shutter failed: %d", code)
	}
	rev4 := int64(resetShutterResp["data"].(map[string]any)["revision"].(float64))
	if rev4 <= rev3 {
		t.Fatalf("expected revision increment on shutter reset: %d -> %d", rev3, rev4)
	}

	// Idempotent reset shutter when already unshot does not increment revision
	code, resetReplay := doJSONReq(r, http.MethodPost, "/api/v1/sessions/"+sessionID+"/together-reset-shutter", "user-a", map[string]any{})
	if code != http.StatusOK || int64(resetReplay["data"].(map[string]any)["revision"].(float64)) != rev4 {
		t.Fatalf("idempotent reset shutter should not increment revision")
	}

	// 5. Reset prompt -> increments revision, clears selectionLockedAt & selectedByUserId
	code, resetPromptResp := doJSONReq(r, http.MethodPost, "/api/v1/sessions/"+sessionID+"/together-reset-prompt", "user-a", nil)
	if code != http.StatusOK {
		t.Fatalf("reset prompt failed: %d", code)
	}
	rpData := resetPromptResp["data"].(map[string]any)
	rev5 := int64(rpData["revision"].(float64))
	if rev5 <= rev4 || rpData["promptLocked"] != false || rpData["captureFormatLocked"] != false {
		t.Fatalf("expected unlocked prompt and incremented revision, got %v", rpData)
	}

	// 6. GetCurrentTogether for partner B returns latest revision
	code, bCurrent := doJSONReq(r, http.MethodGet, "/api/v1/sessions/together/current?date=2026-12-18", "user-b", nil)
	if code != http.StatusOK {
		t.Fatalf("current for user-b failed: %d", code)
	}
	if int64(bCurrent["data"].(map[string]any)["revision"].(float64)) != rev5 {
		t.Fatalf("expected user-b current revision=%d, got %v", rev5, bCurrent["data"])
	}
}
