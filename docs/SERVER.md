# Luminous Server Architecture (Phase 1 & Phase 2)

## 1. Local First Principle

Luminous remains **Local First**. Even if the server or network is completely unreachable:

- Daily shutter gating, camera capture, film/paper rendering, Seasonal Development, Across Time (Half Frame & Double Exposure), CHROMA, Time Journal, Moment Archive, and local exports continue to work without interruption.
- Neither iOS nor Android blocks launch or photography on server reachability.
- Network requests in Phase 1 & Phase 2 are initiated **only** when the user explicitly taps **"测试连接"** in the Debug-only `设置 → 开发者选项 → 服务器连接` screen.

## 2. Technology Stack

- **Language**: Go 1.22
- **HTTP Framework**: Gin (`gin-gonic/gin`)
- **Database**: PostgreSQL 17 (`postgres:17-alpine`) + GORM + `pgx/v5`
- **Migrations**: `golang-migrate/migrate/v4`
- **Logging**: Go standard library `log/slog` (structured JSON in staging/production, text/JSON configurable)
- **Container Runtime**: Docker + Docker Compose v2
- **Ingress**: Cloudflare Tunnel (`cloudflare/cloudflared`) — zero public router port forwarding

## 3. Code Layout (`server/`)

- `cmd/luminous/main.go`: Server entrypoint & `luminous healthcheck` CLI subcommand.
- `internal/app/`: Application wiring, DB connection, storage initialization, graceful HTTP shutdown.
- `internal/config/`: YAML + environment variable configuration (`LUMINOUS_*`) and validation.
- `internal/database/`: PostgreSQL connection pool, retry logic, UTC timezone, migration readiness check.
- `internal/httpserver/`: Gin router, `http.Server` timeouts, JSON 404/405 handlers.
- `internal/middleware/`: `RequestID`, `StructuredLogger`, `Recovery`, `NoCache`, `BodySizeLimit`, `RateLimit`.
- `internal/health/`: `GET /health` and `GET /ready`.
- `internal/version/`: `GET /api/v1/version`, `GET /api/v1/ping`, `GET /api/v1/time`.
- `internal/storage/`: `Storage` & `PresignStorage` interfaces, safe `LocalStorage` (path traversal & symlink protection, atomic writes), and `S3Storage` stub.
- `internal/scheduler/`: Placeholder package for future background jobs.
