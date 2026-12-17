ALTER TABLE users
    DROP CONSTRAINT IF EXISTS chk_users_birthday_pair;

ALTER TABLE users
    DROP COLUMN IF EXISTS birthday_year;

ALTER TABLE users
    ADD CONSTRAINT chk_users_birthday_pair CHECK (
        (birthday_month IS NULL AND birthday_day IS NULL)
        OR (birthday_month BETWEEN 1 AND 12 AND birthday_day BETWEEN 1 AND 31)
    );
