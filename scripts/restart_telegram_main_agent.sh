#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../shared/lib.sh"
load_project_env

systemd_user_restart openclaw-browser-openclaw.service
systemd_user_restart openclaw-gateway.service

print_systemd_status openclaw-browser-openclaw.service
print_systemd_status openclaw-gateway.service
