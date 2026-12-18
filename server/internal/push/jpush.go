package push

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strconv"
	"strings"
	"time"
)

const jpushPartnerChannelID = "luminous_partner"

type JPushProvider struct {
	cfg    JPushConfig
	client *http.Client
}

func NewJPushProvider(cfg JPushConfig, client *http.Client) (*JPushProvider, error) {
	if missing := cfg.Validate(); len(missing) > 0 {
		return nil, fmt.Errorf("jpush configuration incomplete: %s", strings.Join(missing, ", "))
	}
	if strings.TrimSpace(cfg.Endpoint) == "" {
		cfg.Endpoint = "https://api.jpush.cn/v3/push"
	}
	if cfg.RequestTimeout <= 0 {
		cfg.RequestTimeout = 10 * time.Second
	}
	if client == nil {
		client = &http.Client{Timeout: cfg.RequestTimeout}
	}
	return &JPushProvider{cfg: cfg, client: client}, nil
}

func (p *JPushProvider) Send(ctx context.Context, rec DevicePushTokenRecord, event PartnerPushEvent) DeliveryResult {
	regID := strings.TrimSpace(rec.PushToken)
	if regID == "" {
		return DeliveryResult{Permanent: true, DisableToken: true, ErrorCode: "empty_registration_id", Err: errors.New("empty jpush registration id")}
	}

	payload := map[string]any{
		"platform": []string{"android"},
		"audience": map[string]any{
			"registration_id": []string{regID},
		},
		"notification": map[string]any{
			"android": map[string]any{
				"alert":      event.Body,
				"title":      event.Title,
				"channel_id": jpushPartnerChannelID,
				"extras":     event.ToDataMap(),
			},
		},
		"options": map[string]any{
			"time_to_live": 86400,
		},
	}

	bodyBytes, err := json.Marshal(payload)
	if err != nil {
		return DeliveryResult{Permanent: true, ErrorCode: "marshal_failed", Err: err}
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, p.cfg.Endpoint, bytes.NewReader(bodyBytes))
	if err != nil {
		return DeliveryResult{Permanent: true, ErrorCode: "request_build_failed", Err: err}
	}
	creds := base64.StdEncoding.EncodeToString([]byte(p.cfg.AppKey + ":" + p.cfg.MasterSecret))
	req.Header.Set("Authorization", "Basic "+creds)
	req.Header.Set("Content-Type", "application/json")

	resp, err := p.client.Do(req)
	if err != nil {
		return DeliveryResult{ErrorCode: "network_error", Err: err}
	}
	defer resp.Body.Close()

	rawResp, _ := io.ReadAll(io.LimitReader(resp.Body, 4096))
	var parsed struct {
		MsgID string `json:"msg_id"`
		Error *struct {
			Code    int    `json:"code"`
			Message string `json:"message"`
		} `json:"error"`
	}
	_ = json.Unmarshal(rawResp, &parsed)

	if resp.StatusCode == http.StatusOK && parsed.Error == nil {
		return DeliveryResult{ProviderMessageID: parsed.MsgID}
	}

	errCode := fmt.Sprintf("http_%d", resp.StatusCode)
	if parsed.Error != nil && parsed.Error.Code != 0 {
		errCode = fmt.Sprintf("jpush_%d", parsed.Error.Code)
	}

	var retryAfter time.Duration
	if reset := strings.TrimSpace(resp.Header.Get("X-Rate-Limit-Reset")); reset != "" {
		if sec, pErr := strconv.Atoi(reset); pErr == nil && sec > 0 {
			retryAfter = time.Duration(sec) * time.Second
		}
	}

	if parsed.Error != nil {
		switch parsed.Error.Code {
		case 1011:
			// Target registration ID does not exist or is invalid for this AppKey.
			return DeliveryResult{
				ProviderMessageID: parsed.MsgID,
				DisableToken:      true,
				Permanent:         true,
				ErrorCode:         errCode,
				Err:               fmt.Errorf("jpush invalid target (%d): %s", parsed.Error.Code, parsed.Error.Message),
			}
		case 1002, 1003, 1004, 1005:
			return DeliveryResult{
				ProviderMessageID: parsed.MsgID,
				Permanent:         true,
				ErrorCode:         errCode,
				Err:               fmt.Errorf("jpush permanent error (%d): %s", parsed.Error.Code, parsed.Error.Message),
			}
		}
	}

	if resp.StatusCode == http.StatusTooManyRequests || resp.StatusCode >= 500 {
		return DeliveryResult{
			ProviderMessageID: parsed.MsgID,
			RetryAfter:        retryAfter,
			ErrorCode:         errCode,
			Err:               fmt.Errorf("jpush transient error (%d)", resp.StatusCode),
		}
	}

	return DeliveryResult{
		ProviderMessageID: parsed.MsgID,
		Permanent:         resp.StatusCode >= 400 && resp.StatusCode < 500,
		ErrorCode:         errCode,
		Err:               fmt.Errorf("jpush error (%d): %s", resp.StatusCode, errCode),
	}
}
