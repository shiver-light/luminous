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

## Connection Pool Defaults

- `maxOpenConns`: `20` (`production.yaml`: `40`)
- `maxIdleConns`: `5` (`production.yaml`: `10`)
- `connMaxLifetime`: `30m`
