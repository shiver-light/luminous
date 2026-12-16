#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPLOY_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
REPO_ROOT="$(cd "${DEPLOY_DIR}/.." && pwd)"
ENV_FILE="${DEPLOY_DIR}/.env"

load_env() {
  if [ -f "${ENV_FILE}" ]; then
    set -a
    # shellcheck disable=SC1090
    source "${ENV_FILE}"
    set +a
  fi
  DATA_ROOT="${DATA_ROOT:-/Users/raymond/LuminousServer}"
  HOST_HTTP_PORT="${HOST_HTTP_PORT:-8080}"
  POSTGRES_DB="${POSTGRES_DB:-luminous}"
  POSTGRES_USER="${POSTGRES_USER:-luminous}"
}

require_compose() {
  if ! command -v docker >/dev/null 2>&1; then
    echo "[ERROR] docker is not installed." >&2
    exit 1
  fi
  if ! docker info >/dev/null 2>&1; then
    echo "[ERROR] Docker daemon is not running. Start Docker Desktop or OrbStack first." >&2
    exit 1
  fi
  if ! docker compose version >/dev/null 2>&1; then
    echo "[ERROR] 'docker compose' plugin is unavailable." >&2
    exit 1
  fi
}

compose_base() {
  docker compose --project-directory "${DEPLOY_DIR}" -f "${DEPLOY_DIR}/compose.yaml" "$@"
}

compose_with_tunnel() {
  docker compose --project-directory "${DEPLOY_DIR}" \
    -f "${DEPLOY_DIR}/compose.yaml" \
    -f "${DEPLOY_DIR}/compose.tunnel.yaml" \
    "$@"
}
