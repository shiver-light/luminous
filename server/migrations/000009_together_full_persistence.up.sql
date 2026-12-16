CREATE TABLE IF NOT EXISTS together_preferences (
    pairing_id UUID PRIMARY KEY REFERENCES pairings(id) ON DELETE CASCADE,
    inspiration_mode VARCHAR(32) NOT NULL DEFAULT 'chooseOneOfThree',
    capture_format VARCHAR(32) NOT NULL DEFAULT 'single',
    pending_inspiration_mode VARCHAR(32),
    pending_capture_format VARCHAR(32),
    pending_effective_date VARCHAR(10),
    next_role_turn CHAR(1) NOT NULL DEFAULT 'A',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE shared_sessions
    ADD COLUMN IF NOT EXISTS lifecycle_state VARCHAR(32) NOT NULL DEFAULT 'available',
    ADD COLUMN IF NOT EXISTS capture_schedule VARCHAR(16) NOT NULL DEFAULT 'sameDay',
    ADD COLUMN IF NOT EXISTS role_turn CHAR(1) NOT NULL DEFAULT 'A',
    ADD COLUMN IF NOT EXISTS selected_by_user_id UUID,
    ADD COLUMN IF NOT EXISTS assignments_json JSONB,
    ADD COLUMN IF NOT EXISTS role_rotated BOOLEAN NOT NULL DEFAULT FALSE;
