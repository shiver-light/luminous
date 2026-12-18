DROP TABLE IF EXISTS push_outbox;

ALTER TABLE device_push_tokens
    DROP COLUMN IF EXISTS last_error,
    DROP COLUMN IF EXISTS last_failure_at,
    DROP COLUMN IF EXISTS last_success_at,
    DROP COLUMN IF EXISTS created_at;
