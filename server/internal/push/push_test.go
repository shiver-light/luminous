package push

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/x509"
	"encoding/json"
	"encoding/pem"
	"io"
	"net/http"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

type roundTripFunc func(*http.Request) (*http.Response, error)

func (f roundTripFunc) RoundTrip(r *http.Request) (*http.Response, error) {
	return f(r)
}

func jsonResponse(status int, body string, headers map[string]string) *http.Response {
	h := make(http.Header)
	for k, v := range headers {
		h.Set(k, v)
	}
	return &http.Response{
		StatusCode: status,
		Header:     h,
		Body:       io.NopCloser(strings.NewReader(body)),
	}
}

func generateTestECKeyPEM(t *testing.T) []byte {
	t.Helper()
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatalf("generate ec key: %v", err)
	}
	der, err := x509.MarshalPKCS8PrivateKey(key)
	if err != nil {
		t.Fatalf("marshal pkcs8: %v", err)
	}
	return pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: der})
}

func TestAPNsProviderEnvironmentsJWTAndErrorHandling(t *testing.T) {
	pemBytes := generateTestECKeyPEM(t)

	var sandboxHits atomic.Int32
	var prodHits atomic.Int32
	var lastAuth string
	var lastTopic string

	client := &http.Client{
		Transport: roundTripFunc(func(r *http.Request) (*http.Response, error) {
			if r.URL.Host == "api.push.apple.com" {
				prodHits.Add(1)
				return jsonResponse(http.StatusOK, "", map[string]string{"apns-id": "apns-prod-1"}), nil
			}
			sandboxHits.Add(1)
			lastAuth = r.Header.Get("authorization")
			lastTopic = r.Header.Get("apns-topic")
			if strings.HasSuffix(r.URL.Path, "expired-jwt") {
				return jsonResponse(http.StatusForbidden, `{"reason":"ExpiredProviderToken"}`, nil), nil
			}
			if strings.HasSuffix(r.URL.Path, "bad-token") {
				return jsonResponse(http.StatusBadRequest, `{"reason":"BadDeviceToken"}`, nil), nil
			}
			if strings.HasSuffix(r.URL.Path, "rate-limit") {
				return jsonResponse(http.StatusTooManyRequests, `{"reason":"TooManyRequests"}`, map[string]string{"Retry-After": "12"}), nil
			}
			return jsonResponse(http.StatusOK, "", map[string]string{"apns-id": "apns-msg-1"}), nil
		}),
	}

	now := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	provider, err := NewAPNsProviderFromPEM(APNsConfig{
		Enabled:       true,
		KeyID:         "KEY123",
		TeamID:        "TEAM123",
		BundleID:      "com.ray.Luminous",
		SandboxURL:    "https://api.sandbox.push.apple.com",
		ProductionURL: "https://api.push.apple.com",
	}, pemBytes, client, func() time.Time { return now })
	if err != nil {
		t.Fatalf("NewAPNsProviderFromPEM: %v", err)
	}

	ev := NewPartnerEvent(EventPartnerCaptured, "pair-1", "sess-1", 2, "2026-12-18", "", "", now)

	// 1. Sandbox success + JWT cached
	res := provider.Send(context.Background(), DevicePushTokenRecord{
		DeviceID:    "dev-1",
		Platform:    "ios",
		Provider:    "apns",
		PushToken:   "tok-sandbox",
		Environment: "sandbox",
	}, ev)
	if res.Err != nil || res.ProviderMessageID != "apns-msg-1" {
		t.Fatalf("expected sandbox success, got %+v", res)
	}
	if sandboxHits.Load() != 1 || prodHits.Load() != 0 {
		t.Fatalf("unexpected hit counts sandbox=%d prod=%d", sandboxHits.Load(), prodHits.Load())
	}
	if !strings.HasPrefix(lastAuth, "bearer ") || lastTopic != "com.ray.Luminous" {
		t.Fatalf("unexpected headers auth=%q topic=%q", lastAuth, lastTopic)
	}

	// 2. Production routing
	resProd := provider.Send(context.Background(), DevicePushTokenRecord{
		DeviceID:    "dev-2",
		Platform:    "ios",
		Provider:    "apns",
		PushToken:   "tok-prod",
		Environment: "production",
	}, ev)
	if resProd.Err != nil || resProd.ProviderMessageID != "apns-prod-1" || prodHits.Load() != 1 {
		t.Fatalf("expected prod success, got %+v", resProd)
	}

	// 3. BadDeviceToken disables token permanently
	resBad := provider.Send(context.Background(), DevicePushTokenRecord{
		DeviceID:    "dev-3",
		Platform:    "ios",
		Provider:    "apns",
		PushToken:   "bad-token",
		Environment: "sandbox",
	}, ev)
	if !resBad.DisableToken || !resBad.Permanent || resBad.ErrorCode != "BadDeviceToken" {
		t.Fatalf("expected BadDeviceToken disable, got %+v", resBad)
	}

	// 4. Rate limit preserves Retry-After
	res429 := provider.Send(context.Background(), DevicePushTokenRecord{
		DeviceID:    "dev-4",
		Platform:    "ios",
		Provider:    "apns",
		PushToken:   "rate-limit",
		Environment: "sandbox",
	}, ev)
	if res429.Permanent || res429.RetryAfter != 12*time.Second {
		t.Fatalf("expected retryable 429 with 12s RetryAfter, got %+v", res429)
	}
}

func TestJPushProviderDispatchAndInvalidTarget(t *testing.T) {
	var seenAuth string
	var seenBody map[string]any

	client := &http.Client{
		Transport: roundTripFunc(func(r *http.Request) (*http.Response, error) {
			seenAuth = r.Header.Get("Authorization")
			raw, _ := io.ReadAll(r.Body)
			_ = json.Unmarshal(raw, &seenBody)

			audience := seenBody["audience"].(map[string]any)
			regIDs := audience["registration_id"].([]any)
			if regIDs[0] == "invalid-reg" {
				return jsonResponse(http.StatusBadRequest, `{"msg_id":"jp-err-1","error":{"code":1011,"message":"cannot find user by this audience"}}`, nil), nil
			}
			return jsonResponse(http.StatusOK, `{"msg_id":"jp-ok-1"}`, nil), nil
		}),
	}

	provider, err := NewJPushProvider(JPushConfig{
		Enabled:      true,
		AppKey:       "appkey123",
		MasterSecret: "secret456",
		Endpoint:     "https://api.jpush.cn/v3/push",
	}, client)
	if err != nil {
		t.Fatalf("NewJPushProvider: %v", err)
	}

	now := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	ev := NewPartnerEvent(EventPromptSelected, "pair-1", "sess-1", 3, "2026-12-18", "光与影", "", now)

	res := provider.Send(context.Background(), DevicePushTokenRecord{
		DeviceID:  "android-1",
		Platform:  "android",
		Provider:  "jpush",
		PushToken: "reg-valid-1",
	}, ev)
	if res.Err != nil || res.ProviderMessageID != "jp-ok-1" {
		t.Fatalf("expected jpush success, got %+v", res)
	}
	if !strings.HasPrefix(seenAuth, "Basic ") {
		t.Fatalf("expected Basic auth header, got %q", seenAuth)
	}

	resBad := provider.Send(context.Background(), DevicePushTokenRecord{
		DeviceID:  "android-2",
		Platform:  "android",
		Provider:  "jpush",
		PushToken: "invalid-reg",
	}, ev)
	if !resBad.DisableToken || !resBad.Permanent || resBad.ErrorCode != "jpush_1011" {
		t.Fatalf("expected invalid registration id to disable token, got %+v", resBad)
	}
}

type mockProvider struct {
	fn func(rec DevicePushTokenRecord, event PartnerPushEvent) DeliveryResult
}

func (m mockProvider) Send(_ context.Context, rec DevicePushTokenRecord, event PartnerPushEvent) DeliveryResult {
	return m.fn(rec, event)
}

func TestServiceOutboxMultiDeviceRetryIdempotencyAndDissolveCancel(t *testing.T) {
	store := NewMemoryStore()
	now := time.Date(2026, 12, 18, 12, 0, 0, 0, time.UTC)
	clk := func() time.Time { return now }

	svc := NewService(Config{
		Enabled:        true,
		WorkerEnabled:  true,
		WorkerInterval: time.Second,
		MaxRetries:     3,
		APNs:           APNsConfig{Enabled: true},
		JPush:          JPushConfig{Enabled: true},
	}, store, nil, clk)

	var apnsAttempts atomic.Int32
	var jpushAttempts atomic.Int32
	svc.SetProvidersForTest(
		mockProvider{fn: func(rec DevicePushTokenRecord, ev PartnerPushEvent) DeliveryResult {
			n := apnsAttempts.Add(1)
			if n == 1 {
				return DeliveryResult{ErrorCode: "network_error", Err: io.EOF}
			}
			return DeliveryResult{ProviderMessageID: "apns-ok"}
		}},
		mockProvider{fn: func(rec DevicePushTokenRecord, ev PartnerPushEvent) DeliveryResult {
			jpushAttempts.Add(1)
			return DeliveryResult{ProviderMessageID: "jpush-ok"}
		}},
	)

	// Register two devices for user-b (iOS + Android) and one disabled device.
	_ = store.UpsertToken(context.Background(), DevicePushTokenRecord{
		DeviceID: "dev-ios", UserID: "user-b", Platform: "ios", Provider: "apns", PushToken: "tok-ios", Environment: "production", Enabled: true, UpdatedAt: now,
	})
	_ = store.UpsertToken(context.Background(), DevicePushTokenRecord{
		DeviceID: "dev-and", UserID: "user-b", Platform: "android", Provider: "jpush", PushToken: "reg-and", Environment: "production", Enabled: true, UpdatedAt: now,
	})
	_ = store.UpsertToken(context.Background(), DevicePushTokenRecord{
		DeviceID: "dev-off", UserID: "user-b", Platform: "ios", Provider: "apns", PushToken: "tok-off", Environment: "sandbox", Enabled: false, UpdatedAt: now,
	})

	ev := NewPartnerEvent(EventPartnerCaptured, "pair-1", "sess-1", 4, "2026-12-18", "", "", now)
	if err := svc.EmitPartnerEvent(context.Background(), "user-b", ev); err != nil {
		t.Fatalf("EmitPartnerEvent: %v", err)
	}
	// Duplicate emit for same event_id should be ignored idempotently.
	if err := svc.EmitPartnerEvent(context.Background(), "user-b", ev); err != nil {
		t.Fatalf("duplicate EmitPartnerEvent: %v", err)
	}
	if len(store.SnapshotOutbox()) != 2 {
		t.Fatalf("expected 2 outbox rows (disabled device excluded, duplicate ignored), got %d", len(store.SnapshotOutbox()))
	}

	worker := NewWorker(svc)
	worker.ProcessDue(context.Background())

	// Android succeeded on first try; iOS scheduled retry at +5s.
	if jpushAttempts.Load() != 1 || apnsAttempts.Load() != 1 {
		t.Fatalf("unexpected attempts apns=%d jpush=%d", apnsAttempts.Load(), jpushAttempts.Load())
	}

	// Advance clock by 6s and process due again -> iOS succeeds.
	now = now.Add(6 * time.Second)
	worker.ProcessDue(context.Background())
	if apnsAttempts.Load() != 2 {
		t.Fatalf("expected iOS retry attempt 2, got %d", apnsAttempts.Load())
	}

	// Verify pairing_dissolved cancels pending old-pairing events while keeping dissolved event.
	evOld := NewPartnerEvent(EventPromptReset, "pair-1", "sess-1", 5, "2026-12-18", "", "", now)
	_ = svc.EmitPartnerEvent(context.Background(), "user-b", evOld)
	evDissolve := NewPartnerEvent(EventPairingDissolved, "pair-1", "", 0, "2026-12-18", "", "", now)
	_ = svc.EmitPartnerEvent(context.Background(), "user-b", evDissolve)

	var cancelledCount, dissolvedPending int
	for _, row := range store.SnapshotOutbox() {
		if row.EventType == EventPromptReset && row.Status == OutboxStatusCancelled {
			cancelledCount++
		}
		if row.EventType == EventPairingDissolved && row.Status == OutboxStatusPending {
			dissolvedPending++
		}
	}
	if cancelledCount != 2 || dissolvedPending != 2 {
		t.Fatalf("expected old events cancelled (2) and dissolve pending (2), got cancelled=%d dissolved=%d", cancelledCount, dissolvedPending)
	}
}

func TestIncompletePushConfigDoesNotFakeSuccess(t *testing.T) {
	store := NewMemoryStore()
	now := time.Now().UTC()
	_ = store.UpsertToken(context.Background(), DevicePushTokenRecord{
		DeviceID: "dev-ios", UserID: "user-a", Platform: "ios", Provider: "apns", PushToken: "tok", Environment: "production", Enabled: true, UpdatedAt: now,
	})
	svc := NewService(Config{
		Enabled: true,
		APNs:    APNsConfig{Enabled: true}, // Missing KeyID/TeamID/BundleID/Path
	}, store, nil, nil)

	if err := svc.SendDirectTest(context.Background(), "user-a", "ios", EventPartnerCaptured); err == nil {
		t.Fatal("expected error when APNs credentials are incomplete, got nil")
	}
}
