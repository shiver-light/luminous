#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "${SCRIPT_DIR}/_common.sh"

load_env
require_compose

compose_with_tunnel ps
echo ""
curl -fsS "http://127.0.0.1:${HOST_HTTP_PORT}/health" && echo ""
curl -fsS "http://127.0.0.1:${HOST_HTTP_PORT}/ready" && echo ""
