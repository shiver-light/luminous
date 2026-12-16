ALTER TABLE shared_sessions
    DROP COLUMN IF EXISTS confirmed_capture_format,
    DROP COLUMN IF EXISTS capture_format_locked,
    DROP COLUMN IF EXISTS prompt_locked;
