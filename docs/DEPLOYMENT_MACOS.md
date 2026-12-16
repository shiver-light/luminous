# macOS Local Deployment Guide

## Prerequisites

- macOS (Apple Silicon `arm64` or Intel `amd64`)
- Docker Desktop or OrbStack with **Docker Compose v2** (`docker compose`)
- `curl`, `openssl`

## Directory Structure on Host

Persistent data is stored outside the Git repository under `DATA_ROOT` (default `/Users/raymond/LuminousServer`):

```text
/Users/raymond/LuminousServer/
├── postgres/   # PostgreSQL 17 data directory
├── photos/     # LocalStorage root (unused in Phase 1/2)
├── logs/       # Server logs
├── backups/    # pg_dump + photos tarballs
└── secrets/    # cloudflare_tunnel_token (mode 600)
```

## Common Operations

```bash
# 1. Check host environment
./deploy/scripts/check-env.sh

# 2. Initialize directories & generate deploy/.env (only once)
./deploy/scripts/init.sh

# 3. Start PostgreSQL + migrate + Go API
./deploy/scripts/start.sh

# 4. Verify local endpoints
./deploy/scripts/test-api.sh

# 5. Check status / logs / stop / restart
./deploy/scripts/status.sh
./deploy/scripts/logs.sh api
./deploy/scripts/restart.sh
./deploy/scripts/stop.sh

# 6. Backup & restore
./deploy/scripts/backup.sh
./deploy/scripts/restore.sh /Users/raymond/LuminousServer/backups/postgres_<timestamp>.sql.gz
```
