#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "${SCRIPT_DIR}/_common.sh"

load_env
require_compose

TOKEN_FILE="${DATA_ROOT}/secrets/cloudflare_tunnel_token"
if [ ! -s "${TOKEN_FILE}" ]; then
  echo "[ERROR] Missing Cloudflare Tunnel token at ${TOKEN_FILE}. Run ./deploy/scripts/tunnel-set-token.sh first." >&2
  exit 1
fi

compose_with_tunnel up -d cloudflared
compose_with_tunnel ps cloudflared
