#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "${SCRIPT_DIR}/_common.sh"

load_env
require_compose

TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
BACKUP_DIR="${DATA_ROOT}/backups"
mkdir -p "${BACKUP_DIR}"

DB_BACKUP="${BACKUP_DIR}/postgres_${TIMESTAMP}.sql.gz"
PHOTOS_BACKUP="${BACKUP_DIR}/photos_${TIMESTAMP}.tar.gz"

echo "Backing up PostgreSQL to ${DB_BACKUP} ..."
compose_base exec -T postgres pg_dump -U "${POSTGRES_USER}" -d "${POSTGRES_DB}" | gzip -c > "${DB_BACKUP}"

echo "Backing up photos directory to ${PHOTOS_BACKUP} ..."
tar -czf "${PHOTOS_BACKUP}" -C "${DATA_ROOT}" photos

echo "[OK] Backup complete:"
echo "  - ${DB_BACKUP}"
echo "  - ${PHOTOS_BACKUP}"
