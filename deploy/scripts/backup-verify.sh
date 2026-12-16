#!/usr/bin/env bash
set -euo pipefail

# Runs a timestamped PostgreSQL backup, verifies gzip integrity and non-empty SQL dump,
# and prunes backups older than BACKUP_RETENTION_DAYS (default 14).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEPLOY_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENV_FILE="${ENV_FILE:-${DEPLOY_DIR}/.env.prod}"
COMPOSE_FILE="${COMPOSE_FILE:-${DEPLOY_DIR}/compose.prod.yaml}"

if [[ ! -f "${ENV_FILE}" ]]; then
  echo "[ERROR] Missing env file: ${ENV_FILE}" >&2
  exit 1
fi

set -a
# shellcheck disable=SC1090
source "${ENV_FILE}"
set +a

BACKUP_DIR="${DATA_ROOT:-/srv/luminous}/backups"
RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-14}"
TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
DB_BACKUP="${BACKUP_DIR}/postgres_${TIMESTAMP}.sql.gz"
SHA_FILE="${DB_BACKUP}.sha256"

mkdir -p "${BACKUP_DIR}"

echo "[1/4] Dumping PostgreSQL to ${DB_BACKUP} ..."
docker compose --env-file "${ENV_FILE}" -f "${COMPOSE_FILE}" exec -T postgres \
  pg_dump -U "${POSTGRES_USER:-luminous}" -d "${POSTGRES_DB:-luminous}" | gzip -c > "${DB_BACKUP}"

echo "[2/4] Verifying gzip integrity and SQL content ..."
gzip -t "${DB_BACKUP}"
if ! gzip -dc "${DB_BACKUP}" | grep -q "PostgreSQL database dump"; then
  echo "[ERROR] Backup verification failed: missing PostgreSQL dump header" >&2
  exit 1
fi

echo "[3/4] Writing SHA-256 checksum ..."
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum "${DB_BACKUP}" > "${SHA_FILE}"
else
  shasum -a 256 "${DB_BACKUP}" > "${SHA_FILE}"
fi

echo "[4/4] Pruning backups older than ${RETENTION_DAYS} days ..."
find "${BACKUP_DIR}" -type f \( -name "postgres_*.sql.gz" -o -name "postgres_*.sql.gz.sha256" \) -mtime +"${RETENTION_DAYS}" -delete

echo "[OK] Verified backup complete: ${DB_BACKUP}"
