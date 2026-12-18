ALTER TABLE device_push_tokens
    ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    ADD COLUMN IF NOT EXISTS last_success_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS last_failure_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS last_error TEXT NOT NULL DEFAULT '';

CREATE TABLE IF NOT EXISTS push_outbox (
    id UUID PRIMARY KEY,
    event_id TEXT NOT NULL,
    event_type VARCHAR(64) NOT NULL,
    recipient_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_id UUID REFERENCES device_push_tokens(device_id) ON DELETE CASCADE,
    pairing_id UUID,
    session_id UUID,
    revision BIGINT NOT NULL DEFAULT 0,
    payload JSONB NOT NULL,
    status VARCHAR(24) NOT NULL DEFAULT 'pending',
    retry_count INTEGER NOT NULL DEFAULT 0,
    next_retry_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    sent_at TIMESTAMPTZ,
    last_error TEXT NOT NULL DEFAULT ''
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_push_outbox_event_device
    ON push_outbox(event_id, device_id)
    WHERE device_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_push_outbox_dispatch
    ON push_outbox(status, next_retry_at);

CREATE INDEX IF NOT EXISTS idx_push_outbox_pairing
    ON push_outbox(pairing_id, status);
