#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$ROOT_DIR/shared/lib.sh"
load_project_env

PURGE_WORKSPACES=0
PURGE_EXTENSIONS=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --purge-workspaces)
      PURGE_WORKSPACES=1
      shift
      ;;
    --purge-extensions)
      PURGE_EXTENSIONS=1
      shift
      ;;
    --help|-h)
      cat <<'EOF'
Usage: uninstall_all.sh [--purge-workspaces] [--purge-extensions]

Default behavior:
- disable + stop user services/timers
- remove installed systemd unit files
- keep existing ~/.openclaw config, secrets, docs, and workspaces
EOF
      exit 0
      ;;
    *)
      die "Unknown argument: $1"
      ;;
  esac
done

for unit in \
  docs-index.timer \
  docs-index.service \
  docsvc.service \
  openclaw-browser-openclaw.service \
  openclaw-gateway.service; do
  systemd_user_disable_now "$unit"
done

if systemctl --user list-unit-files | grep -q '^docs-sync-index\.timer'; then
  systemd_user_disable_now docs-sync-index.timer
fi
if systemctl --user list-unit-files | grep -q '^docs-sync-index\.service'; then
  systemd_user_disable_now docs-sync-index.service
fi

remove_if_exists "$SYSTEMD_USER_DIR/openclaw-gateway.service"
remove_if_exists "$SYSTEMD_USER_DIR/openclaw-gateway.service.d"
remove_if_exists "$SYSTEMD_USER_DIR/openclaw-browser-openclaw.service"
remove_if_exists "$SYSTEMD_USER_DIR/docsvc.service"
remove_if_exists "$SYSTEMD_USER_DIR/docsvc.service.d"
remove_if_exists "$SYSTEMD_USER_DIR/docs-index.service"
remove_if_exists "$SYSTEMD_USER_DIR/docs-index.timer"

systemd_user_reload

if [[ "$PURGE_WORKSPACES" -eq 1 ]]; then
  remove_if_exists "$MAIN_WORKSPACE"
  remove_if_exists "$DOCS_WORKSPACE"
  warn "Purged workspaces under $OPENCLAW_HOME"
fi

if [[ "$PURGE_EXTENSIONS" -eq 1 ]]; then
  remove_if_exists "$OPENCLAW_HOME/extensions/docsearch"
  warn "Purged docsearch extension directory"
fi

info "Uninstall complete. Secrets and openclaw.json were intentionally preserved."
