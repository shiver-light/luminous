CREATE TABLE IF NOT EXISTS device_push_tokens (
    device_id UUID PRIMARY KEY REFERENCES devices(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    platform VARCHAR(16) NOT NULL,
    provider VARCHAR(16) NOT NULL,
    push_token TEXT NOT NULL,
    environment VARCHAR(16) NOT NULL DEFAULT 'sandbox',
    enabled BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_device_push_tokens_user_id ON device_push_tokens(user_id);

CREATE TABLE IF NOT EXISTS shared_artworks (
    id UUID PRIMARY KEY,
    pairing_id UUID NOT NULL REFERENCES pairings(id) ON DELETE CASCADE,
    session_id UUID NOT NULL REFERENCES shared_sessions(id) ON DELETE CASCADE,
    title VARCHAR(256) NOT NULL,
    capture_format VARCHAR(32) NOT NULL DEFAULT 'single',
    film_stock_id VARCHAR(64) NOT NULL DEFAULT '',
    chroma_hex VARCHAR(16) NOT NULL DEFAULT '',
    left_photo_id UUID REFERENCES shared_photos(id) ON DELETE SET NULL,
    right_photo_id UUID REFERENCES shared_photos(id) ON DELETE SET NULL,
    artwork_date VARCHAR(10) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_shared_artworks_pairing_session
    ON shared_artworks(pairing_id, session_id);

CREATE INDEX IF NOT EXISTS idx_shared_artworks_pairing_updated
    ON shared_artworks(pairing_id, updated_at ASC);

CREATE TABLE IF NOT EXISTS photo_letters (
    id UUID PRIMARY KEY,
    artwork_id UUID NOT NULL REFERENCES shared_artworks(id) ON DELETE CASCADE,
    pairing_id UUID NOT NULL REFERENCES pairings(id) ON DELETE CASCADE,
    sender_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    body TEXT NOT NULL,
    reply_photo_id UUID REFERENCES shared_photos(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_photo_letters_artwork_created
    ON photo_letters(artwork_id, created_at ASC);
