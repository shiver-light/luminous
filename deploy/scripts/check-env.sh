#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "${SCRIPT_DIR}/_common.sh"

load_env

echo "=== Luminous macOS Server Environment Check ==="
echo "Arch: $(uname -m) | macOS: $(sw_vers -productVersion 2>/dev/null || echo unknown)"

if command -v docker >/dev/null 2>&1; then
  echo "[OK] docker: $(docker --version)"
else
  echo "[MISSING] docker CLI not found"
fi

if docker info >/dev/null 2>&1; then
  echo "[OK] docker daemon is running"
else
  echo "[WARN] docker daemon is NOT running"
fi

if docker compose version >/dev/null 2>&1; then
  echo "[OK] $(docker compose version)"
else
  echo "[WARN] 'docker compose' plugin not available"
fi

for cmd in curl openssl go; do
  if command -v "${cmd}" >/dev/null 2>&1; then
    echo "[OK] ${cmd}: $(command -v "${cmd}")"
  else
    echo "[WARN] ${cmd} not found"
  fi
done

if [ -f "${ENV_FILE}" ]; then
  echo "[OK] ${ENV_FILE} exists"
else
  echo "[INFO] ${ENV_FILE} not created yet (run ./deploy/scripts/init.sh)"
fi

if [ -d "${DATA_ROOT}" ]; then
  echo "[OK] DATA_ROOT exists: ${DATA_ROOT}"
else
  echo "[INFO] DATA_ROOT not created yet: ${DATA_ROOT}"
fi

if [ -f "${DATA_ROOT}/secrets/cloudflare_tunnel_token" ]; then
  echo "[OK] Cloudflare Tunnel token file present"
else
  echo "[INFO] Cloudflare Tunnel token not configured yet (run ./deploy/scripts/tunnel-set-token.sh)"
fi

if lsof -nP -iTCP:"${HOST_HTTP_PORT}" -sTCP:LISTEN >/dev/null 2>&1; then
  echo "[WARN] Port ${HOST_HTTP_PORT} is currently in use"
else
  echo "[OK] Port ${HOST_HTTP_PORT} is free"
fi
