ALTER TABLE shared_sessions
    DROP COLUMN IF EXISTS user_a_capture_failed,
    DROP COLUMN IF EXISTS user_b_capture_failed,
    DROP COLUMN IF EXISTS user_a_shoot_op_id,
    DROP COLUMN IF EXISTS user_b_shoot_op_id;
