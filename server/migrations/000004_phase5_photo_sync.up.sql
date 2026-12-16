CREATE TABLE IF NOT EXISTS photo_upload_tickets (
    id UUID PRIMARY KEY,
    session_id UUID NOT NULL REFERENCES shared_sessions(id) ON DELETE CASCADE,
    pairing_id UUID NOT NULL REFERENCES pairings(id) ON DELETE CASCADE,
    uploader_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    storage_key TEXT NOT NULL,
    max_bytes BIGINT NOT NULL,
    status VARCHAR(32) NOT NULL DEFAULT 'issued',
    expires_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_photo_upload_tickets_session ON photo_upload_tickets(session_id);

CREATE TABLE IF NOT EXISTS shared_photos (
    id UUID PRIMARY KEY,
    session_id UUID NOT NULL REFERENCES shared_sessions(id) ON DELETE CASCADE,
    pairing_id UUID NOT NULL REFERENCES pairings(id) ON DELETE CASCADE,
    uploader_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    idempotency_key VARCHAR(128) NOT NULL,
    storage_key TEXT NOT NULL,
    size_bytes BIGINT NOT NULL,
    content_sha256 VARCHAR(64) NOT NULL,
    encryption_alg VARCHAR(32) NOT NULL DEFAULT 'AES-256-GCM',
    encryption_nonce VARCHAR(64) NOT NULL,
    half_frame_slot VARCHAR(16),
    status VARCHAR(32) NOT NULL DEFAULT 'developing',
    reveal_at TIMESTAMPTZ NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_shared_photos_idempotency
    ON shared_photos(uploader_user_id, idempotency_key);

CREATE INDEX IF NOT EXISTS idx_shared_photos_session
    ON shared_photos(session_id, created_at ASC);
