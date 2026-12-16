ALTER TABLE photo_upload_tickets
    DROP CONSTRAINT IF EXISTS photo_upload_tickets_session_id_fkey;

ALTER TABLE shared_photos
    DROP CONSTRAINT IF EXISTS shared_photos_session_id_fkey;

ALTER TABLE shared_artworks
    DROP CONSTRAINT IF EXISTS shared_artworks_session_id_fkey;
