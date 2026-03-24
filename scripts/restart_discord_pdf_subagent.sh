#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../shared/lib.sh"
load_project_env

systemd_user_restart docsvc.service
systemctl --user start docs-index.service || true
if systemd_unit_is_active openclaw-gateway.service; then
  systemd_user_restart openclaw-gateway.service
fi

print_systemd_status docsvc.service
print_systemd_status docs-index.timer
print_systemd_status openclaw-gateway.service
