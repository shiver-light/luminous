#!/usr/bin/env bash
set -euo pipefail

# Production readiness preflight check for Linux hosts.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPLOY_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENV_FILE="${ENV_FILE:-${DEPLOY_DIR}/.env.prod}"
COMPOSE_FILE="${COMPOSE_FILE:-${DEPLOY_DIR}/compose.prod.yaml}"

if [[ ! -f "${ENV_FILE}" ]]; then
  echo "[ERROR] Missing ${ENV_FILE}. Copy deploy/.env.prod.example first." >&2
  exit 1
fi

set -a
# shellcheck disable=SC1090
source "${ENV_FILE}"
set +a

fail=0
check_non_placeholder() {
  local name="$1"
  local val="${!name:-}"
  if [[ -z "${val}" || "${val}" == REPLACE_* ]]; then
    echo "[FAIL] ${name} is unset or still uses placeholder" >&2
    fail=1
  fi
}

check_non_placeholder POSTGRES_PASSWORD
check_non_placeholder AUTH_TOKEN_SECRET

if [[ ${#AUTH_TOKEN_SECRET} -lt 32 ]]; then
  echo "[FAIL] AUTH_TOKEN_SECRET must be at least 32 characters" >&2
  fail=1
fi

if [[ "${STORAGE_DRIVER:-s3}" == "s3" ]]; then
  check_non_placeholder S3_ENDPOINT
  check_non_placeholder S3_BUCKET
  check_non_placeholder S3_ACCESS_KEY_ID
  check_non_placeholder S3_SECRET_ACCESS_KEY
fi

if ! command -v docker >/dev/null 2>&1; then
  echo "[FAIL] docker is not installed" >&2
  fail=1
fi

if [[ "${fail}" -ne 0 ]]; then
  exit 1
fi

echo "[OK] Validating ${COMPOSE_FILE} syntax ..."
docker compose --env-file "${ENV_FILE}" -f "${COMPOSE_FILE}" config -q
echo "[OK] Production preflight passed."
