ALTER TABLE users
    DROP CONSTRAINT IF EXISTS chk_users_birthday_pair;

ALTER TABLE users
    DROP COLUMN IF EXISTS profile_revision,
    DROP COLUMN IF EXISTS share_birthday,
    DROP COLUMN IF EXISTS birthday_day,
    DROP COLUMN IF EXISTS birthday_month,
    DROP COLUMN IF EXISTS nickname;
