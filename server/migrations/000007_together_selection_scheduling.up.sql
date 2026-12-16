ALTER TABLE pairings
    ADD COLUMN IF NOT EXISTS cadence_mode VARCHAR(32) NOT NULL DEFAULT 'occasional',
    ADD COLUMN IF NOT EXISTS cadence_weekday SMALLINT,
    ADD COLUMN IF NOT EXISTS pending_cadence_mode VARCHAR(32),
    ADD COLUMN IF NOT EXISTS pending_cadence_weekday SMALLINT,
    ADD COLUMN IF NOT EXISTS pending_cadence_by UUID,
    ADD COLUMN IF NOT EXISTS decider_turn CHAR(1) NOT NULL DEFAULT 'A';

ALTER TABLE shared_sessions
    ADD COLUMN IF NOT EXISTS revision BIGINT NOT NULL DEFAULT 1,
    ADD COLUMN IF NOT EXISTS starts_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS selection_mode VARCHAR(32) NOT NULL DEFAULT 'random',
    ADD COLUMN IF NOT EXISTS schedule_kind VARCHAR(32) NOT NULL DEFAULT 'today',
    ADD COLUMN IF NOT EXISTS user_a_eligible BOOLEAN,
    ADD COLUMN IF NOT EXISTS user_b_eligible BOOLEAN,
    ADD COLUMN IF NOT EXISTS candidates_json JSONB,
    ADD COLUMN IF NOT EXISTS user_a_choice_id VARCHAR(128),
    ADD COLUMN IF NOT EXISTS user_b_choice_id VARCHAR(128),
    ADD COLUMN IF NOT EXISTS user_a_prompt_json JSONB,
    ADD COLUMN IF NOT EXISTS user_b_prompt_json JSONB,
    ADD COLUMN IF NOT EXISTS selection_locked_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS conflict_resolved_by CHAR(1),
    ADD COLUMN IF NOT EXISTS cancelled_by_user_id UUID,
    ADD COLUMN IF NOT EXISTS cancelled_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS user_a_withdrew_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS user_b_withdrew_at TIMESTAMPTZ;

CREATE TABLE IF NOT EXISTS together_daily_prompt_locks (
    pairing_id UUID NOT NULL REFERENCES pairings(id) ON DELETE CASCADE,
    session_date VARCHAR(10) NOT NULL,
    selection_mode VARCHAR(32) NOT NULL,
    shared_seed BIGINT NOT NULL,
    candidates_json JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (pairing_id, session_date)
);
