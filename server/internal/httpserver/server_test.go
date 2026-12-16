package httpserver

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/luminous-photo/luminous/server/internal/config"
	"github.com/luminous-photo/luminous/server/internal/health"
	"github.com/luminous-photo/luminous/server/internal/version"
)

type stubChecker struct {
	err error
}

func (s stubChecker) CheckReady(ctx context.Context) error {
	return s.err
}

func newTestRouter(checker health.ReadinessChecker, rateLimit int, maxBody int64) http.Handler {
	cfg := config.Default()
	cfg.Environment = "development"
	cfg.Version = "0.1.0"
	cfg.RateLimitPerMinute = rateLimit
	cfg.MaxBodyBytes = maxBody
	logger := slog.New(slog.NewJSONHandler(io.Discard, nil))
	h := health.NewHandler("luminous", checker, logger)
	v := version.NewHandler("luminous", "0.1.0", NowUTC)
	return NewRouter(cfg, logger, h, v, nil, nil, nil, nil, nil, nil, nil, nil)
}

func TestHealthAndReadyEndpoints(t *testing.T) {
	router := newTestRouter(stubChecker{}, 120, 1024)

	rec := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/health", nil)
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /health status=%d, want 200", rec.Code)
	}
	var liveResp map[string]string
	if err := json.Unmarshal(rec.Body.Bytes(), &liveResp); err != nil {
		t.Fatalf("unmarshal /health: %v", err)
	}
	if liveResp["status"] != "ok" || liveResp["service"] != "luminous" {
		t.Fatalf("unexpected /health payload: %v", liveResp)
	}
	if rec.Header().Get("X-Request-Id") == "" {
		t.Fatal("expected X-Request-Id response header")
	}

	rec = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodGet, "/ready", nil)
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /ready status=%d, want 200", rec.Code)
	}

	unreadyRouter := newTestRouter(stubChecker{err: errors.New("db down")}, 120, 1024)
	rec = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodGet, "/ready", nil)
	unreadyRouter.ServeHTTP(rec, req)
	if rec.Code != http.StatusServiceUnavailable {
		t.Fatalf("GET /ready unready status=%d, want 503", rec.Code)
	}
}

func TestVersionPingTimeAndErrorHandling(t *testing.T) {
	router := newTestRouter(stubChecker{}, 120, 1024)

	for _, path := range []string{"/api/v1/version", "/api/v1/ping", "/api/v1/time"} {
		rec := httptest.NewRecorder()
		req := httptest.NewRequest(http.MethodGet, path, nil)
		req.Header.Set("X-Request-Id", "req-test-123")
		router.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("GET %s status=%d, want 200", path, rec.Code)
		}
		if rec.Header().Get("X-Request-Id") == "" {
			t.Fatalf("expected non-empty X-Request-Id for %s", path)
		}
		if !strings.Contains(rec.Header().Get("Cache-Control"), "no-store") {
			t.Fatalf("expected Cache-Control to contain no-store, got %q", rec.Header().Get("Cache-Control"))
		}
	}

	// 404
	rec := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/api/v1/unknown", nil)
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusNotFound {
		t.Fatalf("expected 404, got %d", rec.Code)
	}

	// 405
	rec = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/ping", nil)
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusMethodNotAllowed {
		t.Fatalf("expected 405, got %d", rec.Code)
	}
}

func TestRateLimitAndBodySizeLimit(t *testing.T) {
	router := newTestRouter(stubChecker{}, 2, 10)

	for i := 0; i < 2; i++ {
		rec := httptest.NewRecorder()
		req := httptest.NewRequest(http.MethodGet, "/api/v1/ping", nil)
		req.RemoteAddr = "10.0.0.1:12345"
		router.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("request %d status=%d, want 200", i+1, rec.Code)
		}
	}
	rec := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/api/v1/ping", nil)
	req.RemoteAddr = "10.0.0.1:12345"
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusTooManyRequests {
		t.Fatalf("expected 429 on 3rd request, got %d", rec.Code)
	}

	// Body size limit check with a separate client IP
	rec = httptest.NewRecorder()
	req = httptest.NewRequest(http.MethodPost, "/api/v1/ping", strings.NewReader("0123456789ABCDEF"))
	req.RemoteAddr = "10.0.0.2:12345"
	router.ServeHTTP(rec, req)
	if rec.Code != http.StatusRequestEntityTooLarge {
		t.Fatalf("expected 413 for oversized request body, got %d", rec.Code)
	}
}

func TestGracefulShutdown(t *testing.T) {
	cfg := config.Default()
	cfg.HTTPAddress = "127.0.0.1:0"
	srv := NewHTTPServer(cfg, newTestRouter(stubChecker{}, 120, 1024))

	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	if err := srv.Shutdown(ctx); err != nil {
		t.Fatalf("Shutdown failed: %v", err)
	}
}

func TestMetricsEndpoint(t *testing.T) {
	router := newTestRouter(stubChecker{}, 120, 1024)
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/health", nil))

	rec = httptest.NewRecorder()
	router.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/metrics", nil))
	if rec.Code != http.StatusOK {
		t.Fatalf("GET /metrics status=%d", rec.Code)
	}
	body := rec.Body.String()
	for _, metric := range []string{
		"luminous_uptime_seconds",
		"luminous_http_requests_total",
		"luminous_http_errors_5xx_total",
		"go_goroutines",
	} {
		if !strings.Contains(body, metric) {
			t.Fatalf("expected metric %q in /metrics output", metric)
		}
	}
}
