ALTER TABLE users
    ADD COLUMN IF NOT EXISTS nickname VARCHAR(32),
    ADD COLUMN IF NOT EXISTS birthday_month SMALLINT,
    ADD COLUMN IF NOT EXISTS birthday_day SMALLINT,
    ADD COLUMN IF NOT EXISTS share_birthday BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS profile_revision BIGINT NOT NULL DEFAULT 0;

ALTER TABLE users
    DROP CONSTRAINT IF EXISTS chk_users_birthday_pair;

ALTER TABLE users
    ADD CONSTRAINT chk_users_birthday_pair CHECK (
        (birthday_month IS NULL AND birthday_day IS NULL)
        OR (birthday_month BETWEEN 1 AND 12 AND birthday_day BETWEEN 1 AND 31)
    );
