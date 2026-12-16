#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "${SCRIPT_DIR}/_common.sh"

load_env
require_compose

SERVICE="${1:-}"
if [ -n "${SERVICE}" ]; then
  compose_with_tunnel logs -f --tail=100 "${SERVICE}"
else
  compose_with_tunnel logs -f --tail=100
fi
