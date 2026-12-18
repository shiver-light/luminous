package push

import (
	"bytes"
	"context"
	"crypto/ecdsa"
	"crypto/rand"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"math/big"
	"net/http"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"
)

type DeliveryResult struct {
	ProviderMessageID string
	DisableToken      bool
	Permanent         bool
	RetryAfter        time.Duration
	ErrorCode         string
	Err               error
}

type Provider interface {
	Send(ctx context.Context, rec DevicePushTokenRecord, event PartnerPushEvent) DeliveryResult
}

type APNsProvider struct {
	cfg        APNsConfig
	privateKey *ecdsa.PrivateKey
	client     *http.Client
	now        func() time.Time

	jwtMu       sync.RWMutex
	cachedJWT   string
	jwtIssuedAt time.Time
}

func NewAPNsProvider(cfg APNsConfig, now func() time.Time) (*APNsProvider, error) {
	if missing := cfg.Validate(); len(missing) > 0 {
		return nil, fmt.Errorf("apns configuration incomplete: %s", strings.Join(missing, ", "))
	}
	raw, err := os.ReadFile(cfg.PrivateKeyPath)
	if err != nil {
		return nil, fmt.Errorf("read apns private key: %w", err)
	}
	return NewAPNsProviderFromPEM(cfg, raw, nil, now)
}

func NewAPNsProviderFromPEM(cfg APNsConfig, pemBytes []byte, client *http.Client, now func() time.Time) (*APNsProvider, error) {
	block, _ := pem.Decode(pemBytes)
	if block == nil {
		return nil, errors.New("invalid apns p8 pem")
	}
	parsed, err := x509.ParsePKCS8PrivateKey(block.Bytes)
	if err != nil {
		return nil, fmt.Errorf("parse apns pkcs8 key: %w", err)
	}
	ecKey, ok := parsed.(*ecdsa.PrivateKey)
	if !ok {
		return nil, errors.New("apns private key is not ECDSA")
	}
	if strings.TrimSpace(cfg.SandboxURL) == "" {
		cfg.SandboxURL = "https://api.sandbox.push.apple.com"
	}
	if strings.TrimSpace(cfg.ProductionURL) == "" {
		cfg.ProductionURL = "https://api.push.apple.com"
	}
	if cfg.RequestTimeout <= 0 {
		cfg.RequestTimeout = 10 * time.Second
	}
	if client == nil {
		tr := &http.Transport{
			ForceAttemptHTTP2: true,
			MaxIdleConns:      20,
			IdleConnTimeout:   90 * time.Second,
		}
		client = &http.Client{
			Transport: tr,
			Timeout:   cfg.RequestTimeout,
		}
	}
	if now == nil {
		now = func() time.Time { return time.Now().UTC() }
	}
	return &APNsProvider{
		cfg:        cfg,
		privateKey: ecKey,
		client:     client,
		now:        now,
	}, nil
}

func (p *APNsProvider) Send(ctx context.Context, rec DevicePushTokenRecord, event PartnerPushEvent) DeliveryResult {
	token := strings.TrimSpace(rec.PushToken)
	if token == "" {
		return DeliveryResult{Permanent: true, DisableToken: true, ErrorCode: "empty_token", Err: errors.New("empty apns token")}
	}
	baseURL := p.cfg.SandboxURL
	if strings.EqualFold(rec.Environment, "production") {
		baseURL = p.cfg.ProductionURL
	}
	endpoint := strings.TrimRight(baseURL, "/") + "/3/device/" + token

	jwtToken, err := p.getOrRefreshJWT(false)
	if err != nil {
		return DeliveryResult{ErrorCode: "jwt_sign_failed", Err: err}
	}

	payload := map[string]any{
		"aps": map[string]any{
			"alert": map[string]string{
				"title": event.Title,
				"body":  event.Body,
			},
			"sound": "default",
		},
		"luminous": event.ToDataMap(),
	}
	bodyBytes, err := json.Marshal(payload)
	if err != nil {
		return DeliveryResult{Permanent: true, ErrorCode: "marshal_failed", Err: err}
	}

	res := p.doRequest(ctx, endpoint, jwtToken, event, bodyBytes)
	if res.ErrorCode == "ExpiredProviderToken" {
		if refreshed, rErr := p.getOrRefreshJWT(true); rErr == nil {
			res = p.doRequest(ctx, endpoint, refreshed, event, bodyBytes)
		}
	}
	return res
}

func (p *APNsProvider) doRequest(ctx context.Context, endpoint, jwtToken string, event PartnerPushEvent, bodyBytes []byte) DeliveryResult {
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(bodyBytes))
	if err != nil {
		return DeliveryResult{Permanent: true, ErrorCode: "request_build_failed", Err: err}
	}
	req.Header.Set("authorization", "bearer "+jwtToken)
	req.Header.Set("apns-topic", p.cfg.BundleID)
	req.Header.Set("apns-push-type", "alert")
	req.Header.Set("apns-priority", "10")
	req.Header.Set("apns-expiration", strconv.FormatInt(p.now().UTC().Add(24*time.Hour).Unix(), 10))
	if collapseID := event.CollapseID(); collapseID != "" {
		req.Header.Set("apns-collapse-id", collapseID)
	}

	resp, err := p.client.Do(req)
	if err != nil {
		return DeliveryResult{ErrorCode: "network_error", Err: err}
	}
	defer resp.Body.Close()

	apnsID := strings.TrimSpace(resp.Header.Get("apns-id"))
	rawResp, _ := io.ReadAll(io.LimitReader(resp.Body, 4096))

	if resp.StatusCode == http.StatusOK {
		return DeliveryResult{ProviderMessageID: apnsID}
	}

	var apnsErr struct {
		Reason string `json:"reason"`
	}
	_ = json.Unmarshal(rawResp, &apnsErr)
	reason := strings.TrimSpace(apnsErr.Reason)
	if reason == "" {
		reason = fmt.Sprintf("http_%d", resp.StatusCode)
	}

	var retryAfter time.Duration
	if ra := strings.TrimSpace(resp.Header.Get("Retry-After")); ra != "" {
		if sec, pErr := strconv.Atoi(ra); pErr == nil && sec > 0 {
			retryAfter = time.Duration(sec) * time.Second
		}
	}

	switch resp.StatusCode {
	case http.StatusBadRequest:
		disable := reason == "BadDeviceToken" || reason == "DeviceTokenNotForTopic"
		return DeliveryResult{
			ProviderMessageID: apnsID,
			DisableToken:      disable,
			Permanent:         true,
			ErrorCode:         reason,
			Err:               fmt.Errorf("apns rejected (%d): %s", resp.StatusCode, reason),
		}
	case http.StatusGone:
		return DeliveryResult{
			ProviderMessageID: apnsID,
			DisableToken:      true,
			Permanent:         true,
			ErrorCode:         reason,
			Err:               fmt.Errorf("apns unregistered (410): %s", reason),
		}
	case http.StatusForbidden:
		if reason == "ExpiredProviderToken" {
			p.invalidateJWT()
		}
		return DeliveryResult{
			ProviderMessageID: apnsID,
			Permanent:         reason != "ExpiredProviderToken",
			ErrorCode:         reason,
			Err:               fmt.Errorf("apns auth error (403): %s", reason),
		}
	case http.StatusTooManyRequests:
		return DeliveryResult{
			ProviderMessageID: apnsID,
			RetryAfter:        retryAfter,
			ErrorCode:         reason,
			Err:               fmt.Errorf("apns rate limited (429): %s", reason),
		}
	default:
		return DeliveryResult{
			ProviderMessageID: apnsID,
			Permanent:         resp.StatusCode < 500,
			RetryAfter:        retryAfter,
			ErrorCode:         reason,
			Err:               fmt.Errorf("apns error (%d): %s", resp.StatusCode, reason),
		}
	}
}

func (p *APNsProvider) invalidateJWT() {
	p.jwtMu.Lock()
	p.cachedJWT = ""
	p.jwtIssuedAt = time.Time{}
	p.jwtMu.Unlock()
}

func (p *APNsProvider) getOrRefreshJWT(force bool) (string, error) {
	now := p.now().UTC()
	if !force {
		p.jwtMu.RLock()
		if p.cachedJWT != "" && now.Sub(p.jwtIssuedAt) < 50*time.Minute {
			tok := p.cachedJWT
			p.jwtMu.RUnlock()
			return tok, nil
		}
		p.jwtMu.RUnlock()
	}

	p.jwtMu.Lock()
	defer p.jwtMu.Unlock()
	if !force && p.cachedJWT != "" && now.Sub(p.jwtIssuedAt) < 50*time.Minute {
		return p.cachedJWT, nil
	}

	headerJSON, _ := json.Marshal(map[string]string{
		"alg": "ES256",
		"kid": p.cfg.KeyID,
	})
	claimsJSON, _ := json.Marshal(map[string]any{
		"iss": p.cfg.TeamID,
		"iat": now.Unix(),
	})

	signingInput := base64.RawURLEncoding.EncodeToString(headerJSON) + "." + base64.RawURLEncoding.EncodeToString(claimsJSON)
	digest := sha256.Sum256([]byte(signingInput))
	r, s, err := ecdsa.Sign(rand.Reader, p.privateKey, digest[:])
	if err != nil {
		return "", err
	}
	sig := encodeECDSASignatureP1363(r, s, 32)
	tok := signingInput + "." + base64.RawURLEncoding.EncodeToString(sig)
	p.cachedJWT = tok
	p.jwtIssuedAt = now
	return tok, nil
}

func encodeECDSASignatureP1363(r, s *big.Int, coordSize int) []byte {
	out := make([]byte, coordSize*2)
	rBytes := r.Bytes()
	sBytes := s.Bytes()
	copy(out[coordSize-len(rBytes):coordSize], rBytes)
	copy(out[coordSize*2-len(sBytes):], sBytes)
	return out
}
