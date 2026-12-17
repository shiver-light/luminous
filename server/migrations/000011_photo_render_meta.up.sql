ALTER TABLE shared_photos
    ADD COLUMN IF NOT EXISTS render_meta TEXT;
