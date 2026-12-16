# Luminous macOS Deployment

Docker Compose v2 + PostgreSQL 17 + Go API + Cloudflare Tunnel deployment for macOS.

## Quick Start

```bash
./deploy/scripts/check-env.sh
./deploy/scripts/init.sh
./deploy/scripts/start.sh
./deploy/scripts/test-api.sh
```

## Cloudflare Tunnel

```bash
./deploy/scripts/tunnel-set-token.sh
./deploy/scripts/tunnel-start.sh
./deploy/scripts/test-api.sh https://dev-api.shiverlight.date
```

See [docs/DEPLOYMENT_MACOS.md](../docs/DEPLOYMENT_MACOS.md) and [docs/CLOUDFLARE_TUNNEL.md](../docs/CLOUDFLARE_TUNNEL.md) for details.
