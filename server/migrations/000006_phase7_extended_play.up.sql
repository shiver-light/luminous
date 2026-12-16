CREATE TABLE IF NOT EXISTS film_exchanges (
    id UUID PRIMARY KEY,
    pairing_id UUID NOT NULL REFERENCES pairings(id) ON DELETE CASCADE,
    initiator_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    recipient_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    initiator_photo_id UUID REFERENCES shared_photos(id) ON DELETE SET NULL,
    recipient_photo_id UUID REFERENCES shared_photos(id) ON DELETE SET NULL,
    film_stock_id VARCHAR(64) NOT NULL,
    status VARCHAR(32) NOT NULL DEFAULT 'offered',
    expires_at TIMESTAMPTZ NOT NULL,
    accepted_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS same_moment_windows (
    id UUID PRIMARY KEY,
    pairing_id UUID NOT NULL REFERENCES pairings(id) ON DELETE CASCADE,
    initiator_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    user_a_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    user_b_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    prompt_title VARCHAR(256) NOT NULL,
    user_a_joined_at TIMESTAMPTZ,
    user_b_joined_at TIMESTAMPTZ,
    status VARCHAR(32) NOT NULL DEFAULT 'open',
    expires_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS shared_paper_boxes (
    id UUID PRIMARY KEY,
    pairing_id UUID NOT NULL REFERENCES pairings(id) ON DELETE CASCADE,
    paper_id VARCHAR(64) NOT NULL,
    total_count INT NOT NULL,
    remaining_count INT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS delayed_letters (
    id UUID PRIMARY KEY,
    pairing_id UUID NOT NULL REFERENCES pairings(id) ON DELETE CASCADE,
    sender_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    recipient_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    body TEXT NOT NULL,
    photo_id UUID REFERENCES shared_photos(id) ON DELETE SET NULL,
    deliver_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_delayed_letters_pairing_deliver
    ON delayed_letters(pairing_id, deliver_at ASC);
