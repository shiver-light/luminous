ALTER TABLE users
    ADD COLUMN IF NOT EXISTS birthday_year SMALLINT;

ALTER TABLE users
    DROP CONSTRAINT IF EXISTS chk_users_birthday_pair;

ALTER TABLE users
    ADD CONSTRAINT chk_users_birthday_pair CHECK (
        (birthday_year IS NULL AND birthday_month IS NULL AND birthday_day IS NULL)
        OR (
            (birthday_year IS NULL OR birthday_year BETWEEN 1900 AND 2100)
            AND birthday_month BETWEEN 1 AND 12
            AND birthday_day BETWEEN 1 AND 31
        )
    );
