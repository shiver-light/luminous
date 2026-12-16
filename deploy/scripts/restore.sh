#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "Usage: $0 <path-to-postgres-backup.sql.gz> [path-to-photos-backup.tar.gz]" >&2
  exit 1
fi

DB_BACKUP="$1"
PHOTOS_BACKUP="${2:-}"

if [ ! -f "${DB_BACKUP}" ]; then
  echo "[ERROR] DB backup file not found: ${DB_BACKUP}" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "${SCRIPT_DIR}/_common.sh"

load_env
require_compose

printf "This will overwrite database '%s'. Continue? [y/N]: " "${POSTGRES_DB}"
IFS= read -r CONFIRM
if [ "${CONFIRM}" != "y" ] && [ "${CONFIRM}" != "Y" ]; then
  echo "Aborted."
  exit 0
fi

echo "Restoring PostgreSQL from ${DB_BACKUP} ..."
gzip -dc "${DB_BACKUP}" | compose_base exec -T postgres psql -U "${POSTGRES_USER}" -d "${POSTGRES_DB}"

if [ -n "${PHOTOS_BACKUP}" ]; then
  if [ ! -f "${PHOTOS_BACKUP}" ]; then
    echo "[ERROR] Photos backup file not found: ${PHOTOS_BACKUP}" >&2
    exit 1
  fi
  echo "Restoring photos from ${PHOTOS_BACKUP} ..."
  tar -xzf "${PHOTOS_BACKUP}" -C "${DATA_ROOT}"
fi

echo "[OK] Restore complete."
