#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "${SCRIPT_DIR}/_common.sh"

load_env

TOKEN_DIR="${DATA_ROOT}/secrets"
TOKEN_FILE="${TOKEN_DIR}/cloudflare_tunnel_token"

mkdir -p "${TOKEN_DIR}"
chmod 700 "${TOKEN_DIR}"

printf "Enter Cloudflare Tunnel token (input hidden): "
stty -echo
IFS= read -r TOKEN_VALUE
stty echo
printf "\n"

if [ -z "${TOKEN_VALUE}" ]; then
  echo "[ERROR] Empty token; aborted." >&2
  exit 1
fi

umask 077
printf "%s" "${TOKEN_VALUE}" > "${TOKEN_FILE}"
chmod 600 "${TOKEN_FILE}"
unset TOKEN_VALUE

echo "[OK] Saved Cloudflare Tunnel token to ${TOKEN_FILE} (mode 600)."
