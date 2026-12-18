package push

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"strings"
	"time"
)

type Service struct {
	cfg           Config
	store         Store
	logger        *slog.Logger
	now           func() time.Time
	apnsProvider  Provider
	jpushProvider Provider
	apnsInitErr   error
	jpushInitErr  error
}

func NewService(cfg Config, store Store, logger *slog.Logger, now func() time.Time) *Service {
	if logger == nil {
		logger = slog.Default()
	}
	if now == nil {
		now = func() time.Time { return time.Now().UTC() }
	}
	svc := &Service{
		cfg:    cfg,
		store:  store,
		logger: logger,
		now:    now,
	}

	if cfg.Enabled && cfg.APNs.Enabled {
		if missing := cfg.APNs.Validate(); len(missing) > 0 {
			svc.apnsInitErr = fmt.Errorf("apns_missing_config: %s", strings.Join(missing, ","))
			logger.Error("push_apns_init_failed", slog.String("missing", strings.Join(missing, ",")))
		} else {
			p, err := NewAPNsProvider(cfg.APNs, now)
			if err != nil {
				svc.apnsInitErr = err
				logger.Error("push_apns_init_failed", slog.String("error", err.Error()))
			} else {
				svc.apnsProvider = p
			}
		}
	}

	if cfg.Enabled && cfg.JPush.Enabled {
		if missing := cfg.JPush.Validate(); len(missing) > 0 {
			svc.jpushInitErr = fmt.Errorf("jpush_missing_config: %s", strings.Join(missing, ","))
			logger.Error("push_jpush_init_failed", slog.String("missing", strings.Join(missing, ",")))
		} else {
			p, err := NewJPushProvider(cfg.JPush, nil)
			if err != nil {
				svc.jpushInitErr = err
				logger.Error("push_jpush_init_failed", slog.String("error", err.Error()))
			} else {
				svc.jpushProvider = p
			}
		}
	}

	logger.Info("push_service_initialized",
		slog.Bool("push_enabled", cfg.Enabled),
		slog.Bool("worker_enabled", cfg.WorkerEnabled),
		slog.Bool("apns_enabled", cfg.APNs.Enabled),
		slog.Bool("apns_ready", svc.apnsProvider != nil),
		slog.String("apns_key_id", MaskValue(cfg.APNs.KeyID)),
		slog.String("apns_team_id", MaskValue(cfg.APNs.TeamID)),
		slog.String("apns_bundle_id", cfg.APNs.BundleID),
		slog.Bool("jpush_enabled", cfg.JPush.Enabled),
		slog.Bool("jpush_ready", svc.jpushProvider != nil),
		slog.String("jpush_app_key", MaskValue(cfg.JPush.AppKey)),
	)
	return svc
}

func (s *Service) SetProvidersForTest(apns, jpush Provider) {
	s.apnsProvider = apns
	s.jpushProvider = jpush
	s.apnsInitErr = nil
	s.jpushInitErr = nil
}

func (s *Service) NotifyUser(ctx context.Context, userID, title, body string, data map[string]string) error {
	now := s.now().UTC()
	eventType := EventReplyReceived
	if data != nil && data["eventType"] != "" {
		eventType = data["eventType"]
	}
	pairingID := ""
	sessionID := ""
	artworkID := ""
	dayKey := ""
	if data != nil {
		pairingID = data["pairingId"]
		sessionID = data["sessionId"]
		artworkID = data["artworkId"]
		dayKey = data["dayKey"]
	}
	ev := PartnerPushEvent{
		EventID:    fmt.Sprintf("%s:%s:%s", eventType, userID, newUUIDv4()),
		EventType:  eventType,
		PairingID:  pairingID,
		SessionID:  sessionID,
		DayKey:     dayKey,
		OccurredAt: now.Format(time.RFC3339),
		DeepLink:   buildDeepLink(eventType, pairingID, sessionID, dayKey, artworkID),
		Title:      title,
		Body:       body,
		Extras:     data,
	}
	if strings.TrimSpace(ev.Title) == "" {
		ev.Title = DefaultNotificationTitle
	}
	return s.EmitPartnerEvent(ctx, userID, ev)
}

func (s *Service) EmitPartnerEvent(ctx context.Context, recipientUserID string, event PartnerPushEvent) error {
	if !s.cfg.Enabled || s.store == nil || strings.TrimSpace(recipientUserID) == "" {
		return nil
	}
	if event.EventType == EventPairingDissolved && event.PairingID != "" {
		if err := s.store.CancelPendingForPairing(ctx, event.PairingID); err != nil {
			s.logger.Warn("push_cancel_pending_failed", slog.String("error", err.Error()))
		}
	}

	devices, err := s.store.ListEnabledTokensForUser(ctx, recipientUserID)
	if err != nil {
		return err
	}
	if len(devices) == 0 {
		return nil
	}

	now := s.now().UTC()
	payloadJSON := marshalEventPayload(event)
	var pairingPtr, sessionPtr *string
	if event.PairingID != "" {
		p := event.PairingID
		pairingPtr = &p
	}
	if event.SessionID != "" {
		sid := event.SessionID
		sessionPtr = &sid
	}

	rows := make([]OutboxRecord, 0, len(devices))
	for _, d := range devices {
		did := d.DeviceID
		rows = append(rows, OutboxRecord{
			ID:              newUUIDv4(),
			EventID:         event.EventID,
			EventType:       event.EventType,
			RecipientUserID: recipientUserID,
			DeviceID:        &did,
			PairingID:       pairingPtr,
			SessionID:       sessionPtr,
			Revision:        event.Revision,
			Payload:         payloadJSON,
			Status:          OutboxStatusPending,
			RetryCount:      0,
			NextRetryAt:     now,
			CreatedAt:       now,
		})
	}
	return s.store.EnqueueOutbox(ctx, rows)
}

func (s *Service) SendDirectTest(ctx context.Context, userID, platformFilter, eventType string) error {
	if !s.cfg.Enabled {
		return errors.New("push is disabled (PUSH_ENABLED=false)")
	}
	if strings.TrimSpace(eventType) == "" {
		eventType = EventPartnerCaptured
	}
	devices, err := s.store.ListEnabledTokensForUser(ctx, userID)
	if err != nil {
		return err
	}
	if len(devices) == 0 {
		return fmt.Errorf("no enabled push devices found for user %s", hashIdentifier(userID))
	}
	now := s.now().UTC()
	ev := NewPartnerEvent(eventType, "", "", 1, now.Format("2006-01-02"), "测试灵感", "", now)

	sentCount := 0
	var errs []string
	for _, dev := range devices {
		if platformFilter != "" && !strings.EqualFold(dev.Platform, platformFilter) {
			continue
		}
		res := s.sendToDevice(ctx, dev, ev)
		if res.Err != nil {
			errs = append(errs, fmt.Sprintf("%s/%s: %v", dev.Platform, dev.Provider, res.Err))
			_ = s.store.MarkTokenFailure(ctx, dev.DeviceID, res.ErrorCode, res.DisableToken, s.now().UTC())
		} else {
			sentCount++
			_ = s.store.MarkTokenSuccess(ctx, dev.DeviceID, s.now().UTC())
		}
	}
	if sentCount == 0 && len(errs) > 0 {
		return errors.New(strings.Join(errs, "; "))
	}
	if sentCount == 0 {
		return errors.New("no matching enabled devices")
	}
	if len(errs) > 0 {
		return fmt.Errorf("partial success (%d sent), errors: %s", sentCount, strings.Join(errs, "; "))
	}
	return nil
}

func (s *Service) sendToDevice(ctx context.Context, dev DevicePushTokenRecord, event PartnerPushEvent) DeliveryResult {
	platform := strings.ToLower(strings.TrimSpace(dev.Platform))
	provider := strings.ToLower(strings.TrimSpace(dev.Provider))

	switch {
	case platform == "ios" && provider == "apns":
		if !s.cfg.APNs.Enabled {
			return DeliveryResult{Permanent: true, ErrorCode: "apns_disabled", Err: errors.New("apns provider disabled")}
		}
		if s.apnsProvider == nil {
			err := s.apnsInitErr
			if err == nil {
				err = errors.New("apns provider not initialized")
			}
			return DeliveryResult{Permanent: true, ErrorCode: "apns_not_configured", Err: err}
		}
		return s.apnsProvider.Send(ctx, dev, event)
	case platform == "android" && (provider == "jpush" || provider == "fcm"):
		if !s.cfg.JPush.Enabled {
			return DeliveryResult{Permanent: true, ErrorCode: "jpush_disabled", Err: errors.New("jpush provider disabled")}
		}
		if s.jpushProvider == nil {
			err := s.jpushInitErr
			if err == nil {
				err = errors.New("jpush provider not initialized")
			}
			return DeliveryResult{Permanent: true, ErrorCode: "jpush_not_configured", Err: err}
		}
		return s.jpushProvider.Send(ctx, dev, event)
	default:
		return DeliveryResult{
			Permanent: true,
			ErrorCode: "unsupported_provider",
			Err:       fmt.Errorf("unsupported platform/provider: %s/%s", platform, provider),
		}
	}
}

func hashIdentifier(raw string) string {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return "none"
	}
	sum := sha256.Sum256([]byte(trimmed))
	return hex.EncodeToString(sum[:6])
}

func decodeEventPayload(raw string) (PartnerPushEvent, error) {
	var ev PartnerPushEvent
	err := json.Unmarshal([]byte(raw), &ev)
	return ev, err
}
