DROP TABLE IF EXISTS together_daily_prompt_locks;

ALTER TABLE shared_sessions
    DROP COLUMN IF EXISTS user_b_withdrew_at,
    DROP COLUMN IF EXISTS user_a_withdrew_at,
    DROP COLUMN IF EXISTS cancelled_at,
    DROP COLUMN IF EXISTS cancelled_by_user_id,
    DROP COLUMN IF EXISTS conflict_resolved_by,
    DROP COLUMN IF EXISTS selection_locked_at,
    DROP COLUMN IF EXISTS user_b_prompt_json,
    DROP COLUMN IF EXISTS user_a_prompt_json,
    DROP COLUMN IF EXISTS user_b_choice_id,
    DROP COLUMN IF EXISTS user_a_choice_id,
    DROP COLUMN IF EXISTS candidates_json,
    DROP COLUMN IF EXISTS user_b_eligible,
    DROP COLUMN IF EXISTS user_a_eligible,
    DROP COLUMN IF EXISTS schedule_kind,
    DROP COLUMN IF EXISTS selection_mode,
    DROP COLUMN IF EXISTS starts_at,
    DROP COLUMN IF EXISTS revision;

ALTER TABLE pairings
    DROP COLUMN IF EXISTS decider_turn,
    DROP COLUMN IF EXISTS pending_cadence_by,
    DROP COLUMN IF EXISTS pending_cadence_weekday,
    DROP COLUMN IF EXISTS pending_cadence_mode,
    DROP COLUMN IF EXISTS cadence_weekday,
    DROP COLUMN IF EXISTS cadence_mode;
