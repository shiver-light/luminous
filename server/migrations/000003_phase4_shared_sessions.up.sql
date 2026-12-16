CREATE TABLE IF NOT EXISTS shared_sessions (
    id UUID PRIMARY KEY,
    pairing_id UUID NOT NULL REFERENCES pairings(id) ON DELETE CASCADE,
    session_date VARCHAR(10) NOT NULL,
    initiator_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    user_a_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    user_b_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    initiator_timezone VARCHAR(64) NOT NULL DEFAULT 'UTC',
    partner_timezone VARCHAR(64),
    shared_seed BIGINT NOT NULL,
    prompt_id VARCHAR(128) NOT NULL,
    prompt_title VARCHAR(256) NOT NULL,
    prompt_type VARCHAR(64) NOT NULL,
    capture_format VARCHAR(32) NOT NULL DEFAULT 'single',
    status VARCHAR(32) NOT NULL DEFAULT 'waiting_partner',
    user_a_shot_at TIMESTAMPTZ,
    user_b_shot_at TIMESTAMPTZ,
    expires_at TIMESTAMPTZ NOT NULL,
    completed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_shared_sessions_active_pairing_date
    ON shared_sessions(pairing_id, session_date)
    WHERE status <> 'expired';

CREATE INDEX IF NOT EXISTS idx_shared_sessions_pairing_created
    ON shared_sessions(pairing_id, created_at DESC);
