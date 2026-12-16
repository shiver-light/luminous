# Luminous Server Database

## Engine & Configuration

- **Engine**: PostgreSQL 17 (`postgres:17-alpine`)
- **Timezone**: `UTC` (all timestamps stored as `TIMESTAMPTZ`)
- **Network Isolation**: Bound only to internal Docker `luminous_backend` network (host port `5432` is NOT exposed).
- **Data Directory on macOS**: `${DATA_ROOT}/postgres` (default `/Users/raymond/LuminousServer/postgres`).

## Migrations

Managed via `golang-migrate` (`server/migrations/`):

- `000001_init_system_metadata.up.sql` / `.down.sql`:
  - Creates `system_metadata` (`key VARCHAR(128) PRIMARY KEY`, `value TEXT NOT NULL`, `updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()`).
  - Seeds `schema_baseline = phase1_phase2`.
- `000002_phase3_identity_pairing.up.sql` / `.down.sql`:
  - `users`: Anonymous user records (`id UUID PRIMARY KEY`, `status`, `created_at`, `updated_at`).
  - `devices`: Per-device ECDSA P-256 SPKI public keys (`id`, `user_id`, `platform`, `device_name`, `public_key`).
  - `auth_challenges`: Single-use nonces for device signature verification (`id`, `device_id`, `nonce`, `expires_at`, `consumed_at`).
  - `auth_sessions`: Refresh token SHA-256 hashes with rotation & revocation (`id`, `user_id`, `device_id`, `refresh_token_hash`, `expires_at`, `revoked_at`).
  - `pairings`: Two-person pairing lifecycle (`id`, `user_a_id`, `user_b_id`, `invite_code`, `status`, `expires_at`, `paired_at`, `dissolved_at`).
- `000003_phase4_shared_sessions.up.sql` / `.down.sql`:
  - `shared_sessions`: Two-person shared photography session (`id`, `pairing_id`, `session_date`, `shared_seed`, `prompt_id`/`prompt_title`/`prompt_type`, `capture_format`, `initiator_timezone`, `partner_timezone`, `status` [`waiting_partner`/`ready`/`in_progress`/`completed`/`expired`], `user_a_shot_at`, `user_b_shot_at`, `expires_at`, `completed_at`).
- `000004_phase5_photo_sync.up.sql` / `.down.sql`:
  - `photo_upload_tickets`: Short-lived authorized upload tickets (`id`, `session_id`, `pairing_id`, `uploader_user_id`, `storage_key`, `max_bytes`, `status`, `expires_at`).
  - `shared_photos`: Encrypted shared photo records (`id`, `session_id`, `pairing_id`, `uploader_user_id`, `idempotency_key`, `storage_key`, `size_bytes`, `content_sha256`, `encryption_alg`, `encryption_nonce`, `half_frame_slot`, `status` [`developing`/`revealed`/`expired`/`deleted`], `reveal_at`, `expires_at`).
- `000005_phase6_shared_album.up.sql` / `.down.sql`:
  - `device_push_tokens`: APNs / FCM push tokens per device (`device_id`, `user_id`, `platform`, `provider`, `push_token`, `environment`, `enabled`).
  - `shared_artworks`: Shared album artwork metadata (`id`, `pairing_id`, `session_id`, `title`, `capture_format`, `film_stock_id`, `chroma_hex`, `left_photo_id`, `right_photo_id`, `artwork_date`, `updated_at`).
  - `photo_letters`: Photo letters attached to shared artworks (`id`, `artwork_id`, `pairing_id`, `sender_user_id`, `body`, `reply_photo_id`, `created_at`).
- `000006_phase7_extended_play.up.sql` / `.down.sql`:
  - `film_exchanges`: Two-person film exchange records (`id`, `pairing_id`, `initiator_user_id`, `recipient_user_id`, `initiator_photo_id`, `recipient_photo_id`, `film_stock_id`, `status`, `expires_at`, `created_at`, `accepted_at`).
  - `same_moment_windows`: Time-boxed same-moment capture windows (`id`, `pairing_id`, `initiator_user_id`, `prompt_title`, `status`, `expires_at`, `responded_by_user_id`, `created_at`, `matched_at`).
  - `shared_paper_boxes`: Shared Polaroid paper boxes with atomic remaining count (`id`, `pairing_id`, `creator_user_id`, `paper_id`, `total_count`, `remaining_count`, `created_at`, `updated_at`).
  - `delayed_letters`: Time-locked delayed letters sealed until `deliver_at` (`id`, `pairing_id`, `sender_user_id`, `recipient_user_id`, `body`, `photo_id`, `deliver_at`, `created_at`).
- `000007_together_selection_scheduling.up.sql` / `.down.sql`:
  - Extends `pairings` with `cadence_mode`, `pending_cadence_mode`, `decider_turn`.
  - Extends `shared_sessions` with `revision`, `starts_at`, `selection_mode`, `schedule_kind`, eligibility & selection columns.
  - Adds `together_daily_prompt_locks` (`PRIMARY KEY (pairing_id, session_date)`) to prevent re-rolling on cancel/re-invite.

## Connection Pool Defaults

- `maxOpenConns`: `20` (`production.yaml`: `40`)
- `maxIdleConns`: `5` (`production.yaml`: `10`)
- `connMaxLifetime`: `30m`
