package push

import (
	"context"
	"log/slog"
	"sync"
	"time"
)

var defaultRetryBackoffs = []time.Duration{
	5 * time.Second,
	15 * time.Second,
	60 * time.Second,
	300 * time.Second,
}

type Worker struct {
	svc      *Service
	interval time.Duration
	maxRetry int

	stopCh chan struct{}
	wg     sync.WaitGroup
}

func NewWorker(svc *Service) *Worker {
	interval := svc.cfg.WorkerInterval
	if interval <= 0 {
		interval = 2 * time.Second
	}
	maxRetry := svc.cfg.MaxRetries
	if maxRetry <= 0 {
		maxRetry = len(defaultRetryBackoffs)
	}
	return &Worker{
		svc:      svc,
		interval: interval,
		maxRetry: maxRetry,
		stopCh:   make(chan struct{}),
	}
}

func (w *Worker) Start(ctx context.Context) {
	if w.svc == nil || !w.svc.cfg.Enabled || !w.svc.cfg.WorkerEnabled || w.svc.store == nil {
		return
	}
	if err := w.svc.store.ResetProcessingOutbox(ctx, w.svc.now().UTC()); err != nil {
		w.svc.logger.Warn("push_worker_recover_failed", slog.String("error", err.Error()))
	}
	w.wg.Add(1)
	go func() {
		defer w.wg.Done()
		ticker := time.NewTicker(w.interval)
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-w.stopCh:
				return
			case <-ticker.C:
				w.ProcessDue(ctx)
			}
		}
	}()
}

func (w *Worker) Stop() {
	select {
	case <-w.stopCh:
	default:
		close(w.stopCh)
	}
	w.wg.Wait()
}

func (w *Worker) ProcessDue(ctx context.Context) {
	if w.svc == nil || w.svc.store == nil || !w.svc.cfg.Enabled {
		return
	}
	now := w.svc.now().UTC()
	rows, err := w.svc.store.ClaimDueOutbox(ctx, now, 20)
	if err != nil {
		w.svc.logger.Warn("push_outbox_claim_failed", slog.String("error", err.Error()))
		return
	}
	for _, row := range rows {
		w.processRow(ctx, row)
	}
}

func (w *Worker) processRow(ctx context.Context, row OutboxRecord) {
	start := w.svc.now().UTC()
	if superseded, reason := w.svc.store.IsEventSuperseded(ctx, row); superseded {
		_ = w.svc.store.MarkOutboxCancelled(ctx, row.ID, reason)
		w.logResult(row, "", "", "", "cancelled", reason, 0)
		return
	}

	if row.DeviceID == nil || *row.DeviceID == "" {
		_ = w.svc.store.MarkOutboxCancelled(ctx, row.ID, "missing_device_id")
		return
	}

	dev, err := w.svc.store.GetTokenByDeviceID(ctx, *row.DeviceID)
	if err != nil || dev == nil || !dev.Enabled || dev.UserID != row.RecipientUserID {
		_ = w.svc.store.MarkOutboxCancelled(ctx, row.ID, "device_disabled_or_reassigned")
		w.logResult(row, "", "", "", "cancelled", "device_disabled_or_reassigned", 0)
		return
	}

	ev, err := decodeEventPayload(row.Payload)
	if err != nil {
		_ = w.svc.store.MarkOutboxFailed(ctx, row.ID, "invalid_payload")
		w.logResult(row, dev.Provider, dev.Environment, "", "failed", "invalid_payload", 0)
		return
	}

	res := w.svc.sendToDevice(ctx, *dev, ev)
	durationMs := w.svc.now().UTC().Sub(start).Milliseconds()

	if res.Err == nil {
		now := w.svc.now().UTC()
		_ = w.svc.store.MarkTokenSuccess(ctx, dev.DeviceID, now)
		_ = w.svc.store.MarkOutboxSent(ctx, row.ID, now)
		w.logResult(row, dev.Provider, dev.Environment, res.ProviderMessageID, "sent", "", durationMs)
		return
	}

	now := w.svc.now().UTC()
	_ = w.svc.store.MarkTokenFailure(ctx, dev.DeviceID, res.ErrorCode, res.DisableToken, now)

	if res.Permanent || row.RetryCount >= w.maxRetry {
		_ = w.svc.store.MarkOutboxFailed(ctx, row.ID, res.ErrorCode)
		w.logResult(row, dev.Provider, dev.Environment, res.ProviderMessageID, "failed", res.ErrorCode, durationMs)
		return
	}

	backoff := nextBackoffDuration(row.RetryCount, res.RetryAfter)
	nextAt := now.Add(backoff)
	_ = w.svc.store.MarkOutboxRetry(ctx, row.ID, row.RetryCount+1, nextAt, res.ErrorCode)
	w.logResult(row, dev.Provider, dev.Environment, res.ProviderMessageID, "retry_scheduled", res.ErrorCode, durationMs)
}

func nextBackoffDuration(retryCount int, retryAfter time.Duration) time.Duration {
	if retryAfter > 0 {
		return retryAfter
	}
	if retryCount < 0 {
		retryCount = 0
	}
	if retryCount >= len(defaultRetryBackoffs) {
		return defaultRetryBackoffs[len(defaultRetryBackoffs)-1]
	}
	return defaultRetryBackoffs[retryCount]
}

func (w *Worker) logResult(row OutboxRecord, provider, env, providerMsgID, result, errCode string, durationMs int64) {
	deviceHash := "none"
	if row.DeviceID != nil {
		deviceHash = hashIdentifier(*row.DeviceID)
	}
	w.svc.logger.Info("push_delivery",
		slog.String("event_id", row.EventID),
		slog.String("event_type", row.EventType),
		slog.String("provider", provider),
		slog.String("environment", env),
		slog.String("recipient_hash", hashIdentifier(row.RecipientUserID)),
		slog.String("device_hash", deviceHash),
		slog.String("provider_message_id", providerMsgID),
		slog.String("result", result),
		slog.String("error_code", errCode),
		slog.Int("retry_count", row.RetryCount),
		slog.Int64("duration_ms", durationMs),
	)
}
