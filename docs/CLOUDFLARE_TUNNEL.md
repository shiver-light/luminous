# Cloudflare Tunnel Setup (`shiverlight.date`)

Luminous publishes the local Mac Go API over HTTPS without opening home router ports or requiring a public IPv4 address.

## Architecture

`Mobile App (iOS / Android)` → `https://dev-api.shiverlight.date` (Cloudflare Edge TLS) → `cloudflared` container (`luminous_frontend` network) → `http://api:8080`

## Cloudflare Zero Trust Dashboard Configuration

1. Open **Cloudflare Zero Trust → Networks → Tunnels → Create a tunnel**.
2. Choose **Cloudflared**, name the tunnel (e.g., `luminous-mac-dev`).
3. Copy the tunnel token (do **not** paste it into Git or `.env`).
4. Under **Public Hostname**, add:
   - **Subdomain**: `dev-api`
   - **Domain**: `shiverlight.date`
   - **Service Type**: `HTTP`
   - **URL**: `api:8080`
5. *(Reserved for Production)* Add `api.shiverlight.date` → `http://api:8080` when promoting to production.

## Local Activation

```bash
# Store token securely in ${DATA_ROOT}/secrets/cloudflare_tunnel_token (mode 600, hidden input)
./deploy/scripts/tunnel-set-token.sh

# Start cloudflared container
./deploy/scripts/tunnel-start.sh

# Verify public HTTPS endpoints
./deploy/scripts/test-api.sh https://dev-api.shiverlight.date

# Stop tunnel without stopping local API/DB
./deploy/scripts/tunnel-stop.sh
```
