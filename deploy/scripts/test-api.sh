#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "${SCRIPT_DIR}/_common.sh"

load_env

BASE_URL="${1:-http://127.0.0.1:${HOST_HTTP_PORT}}"
echo "Testing Luminous API at ${BASE_URL} ..."

for path in "/health" "/ready" "/api/v1/version" "/api/v1/ping" "/api/v1/time"; do
  echo "--- GET ${path} ---"
  curl --noproxy 127.0.0.1,localhost -fsS -i "${BASE_URL}${path}"
  echo ""
done

echo "[OK] All Phase 1/2 endpoints responded successfully."
