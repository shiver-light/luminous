# Luminous Server (Phase 1 & Phase 2)

Go HTTP API server for **Luminous (灵光摄影)** running behind Docker + PostgreSQL 17 and published securely via Cloudflare Tunnel (`https://dev-api.shiverlight.date` / `https://api.shiverlight.date`).

> **Local First**: Core photography, daily shutter, Across Time, CHROMA, and calendar archive remain 100% offline-first on iOS and Android. The server currently provides health, readiness, version, ping, time, PostgreSQL migration readiness, and storage abstractions only.

## Directory Layout

- `cmd/luminous/main.go`: Server entrypoint and `luminous healthcheck` CLI subcommand.
- `internal/config/`: YAML + environment variable configuration loader & validator.
- `internal/database/`: PostgreSQL 17 connection pool, retry logic, and migration readiness check.
- `internal/httpserver/`: Gin router, timeouts, 404/405 JSON error handling.
- `internal/middleware/`: Request ID, structured `slog` logging, panic recovery, body size limit, `no-store` cache headers, per-IP rate limiting.
- `internal/health/`: `GET /health` and `GET /ready`.
- `internal/version/`: `GET /api/v1/version`, `GET /api/v1/ping`, `GET /api/v1/time`.
- `internal/storage/`: `Storage` & `PresignStorage` interfaces, safe `LocalStorage`, and `S3Storage` stub.
- `migrations/`: `golang-migrate` SQL migration files.
- `configs/`: `development.yaml`, `staging.yaml`, `production.yaml`.

## Local Development

```bash
cd server
go mod tidy
go vet ./...
go test -race ./...
```
