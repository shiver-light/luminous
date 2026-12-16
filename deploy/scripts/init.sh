#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "${SCRIPT_DIR}/_common.sh"

load_env

mkdir -p \
  "${DATA_ROOT}/postgres" \
  "${DATA_ROOT}/photos" \
  "${DATA_ROOT}/logs" \
  "${DATA_ROOT}/backups" \
  "${DATA_ROOT}/secrets"

chmod 700 "${DATA_ROOT}/secrets"

if [ ! -f "${ENV_FILE}" ]; then
  cp "${DEPLOY_DIR}/.env.example" "${ENV_FILE}"
  GENERATED_PW="$(openssl rand -hex 24)"
  # macOS sed in-place syntax
  sed -i '' "s|^POSTGRES_PASSWORD=.*|POSTGRES_PASSWORD=${GENERATED_PW}|" "${ENV_FILE}"
  chmod 600 "${ENV_FILE}"
  echo "[OK] Created ${ENV_FILE} with generated POSTGRES_PASSWORD."
else
  echo "[OK] ${ENV_FILE} already exists; keeping existing values."
fi

echo "[OK] Initialized persistent directories under ${DATA_ROOT}."
