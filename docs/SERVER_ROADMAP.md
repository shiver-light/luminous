# Luminous Server Roadmap

## Phase 1 & Phase 2 — Infrastructure & Connectivity (Current)
- [x] Go 1.22 + Gin + PostgreSQL 17 + GORM + `golang-migrate` server skeleton (`server/`).
- [x] `GET /health`, `GET /ready`, `GET /api/v1/version`, `GET /api/v1/ping`, `GET /api/v1/time`, unified JSON errors, rate limit, body limit, and graceful shutdown.
- [x] `LocalStorage` (path-traversal/symlink safe) & `S3Storage` stub interface.
- [x] Multi-stage `Dockerfile`, `deploy/compose.yaml`, `deploy/compose.tunnel.yaml`, and macOS lifecycle/backup scripts.
- [x] `shared/api/openapi.yaml` contract.
- [x] iOS & Android network layers + Debug-only `服务器连接` screen (hidden in Release builds).

## Phase 3+ — Future Collaborative Features (Not Yet Implemented)
- Anonymous user identity & device registration
- Two-person pairing & shared daily prompts
- Two-person Half Frame (`双人半格`) & film exchange (`交换底片`)
- Same Moment (`同一时刻`), Photo Letter (`摄影回信`), Delayed Letter (`延迟来信`)
- Shared paper box, two-person album, shared sky, and anonymous photography exhibition
