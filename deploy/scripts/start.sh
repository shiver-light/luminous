#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "${SCRIPT_DIR}/_common.sh"

load_env
require_compose

if [ ! -f "${ENV_FILE}" ]; then
  echo "[ERROR] ${ENV_FILE} missing. Run ./deploy/scripts/init.sh first." >&2
  exit 1
fi

compose_base up -d --build
compose_base ps
