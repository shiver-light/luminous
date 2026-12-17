ALTER TABLE shared_sessions
    ADD COLUMN IF NOT EXISTS user_a_shoot_op_id TEXT,
    ADD COLUMN IF NOT EXISTS user_b_shoot_op_id TEXT,
    ADD COLUMN IF NOT EXISTS user_a_capture_failed BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS user_b_capture_failed BOOLEAN NOT NULL DEFAULT FALSE;
