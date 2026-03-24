#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../shared/lib.sh"
load_project_env

COMPONENT="all"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --component)
      COMPONENT="${2:-all}"
      shift 2
      ;;
    --help|-h)
      cat <<'EOF'
Usage: scripts/install_systemd_units.sh [--component all|telegram|discord]
EOF
      exit 0
      ;;
    *)
      die "Unknown argument: $1"
      ;;
  esac
done

require_cmd envsubst
ensure_user_systemd_dir

export OPENCLAW_GATEWAY_PORT OPENCLAW_BROWSER_PORT DOCSVC_PORT DOCS_INDEX_INTERVAL_MINUTES

install_telegram_units() {
  render_template_to_file \
    "$PROJECT_ROOT/systemd/openclaw-gateway.service" \
    "$SYSTEMD_USER_DIR/openclaw-gateway.service"
  install_systemd_file \
    "$PROJECT_ROOT/systemd/openclaw-gateway.service.d/override.conf" \
    "$SYSTEMD_USER_DIR/openclaw-gateway.service.d/override.conf"
  install_systemd_file \
    "$PROJECT_ROOT/systemd/openclaw-gateway.service.d/security-hardening.conf" \
    "$SYSTEMD_USER_DIR/openclaw-gateway.service.d/security-hardening.conf"

  render_template_to_file \
    "$PROJECT_ROOT/systemd/openclaw-browser-openclaw.service" \
    "$SYSTEMD_USER_DIR/openclaw-browser-openclaw.service"
}

install_discord_units() {
  render_template_to_file \
    "$PROJECT_ROOT/systemd/docsvc.service" \
    "$SYSTEMD_USER_DIR/docsvc.service"
  install_systemd_file \
    "$PROJECT_ROOT/systemd/docsvc.service.d/security-hardening.conf" \
    "$SYSTEMD_USER_DIR/docsvc.service.d/security-hardening.conf"

  install_systemd_file \
    "$PROJECT_ROOT/systemd/docs-index.service" \
    "$SYSTEMD_USER_DIR/docs-index.service"
  render_template_to_file \
    "$PROJECT_ROOT/systemd/docs-index.timer" \
    "$SYSTEMD_USER_DIR/docs-index.timer"
}

case "$COMPONENT" in
  all)
    install_telegram_units
    install_discord_units
    ;;
  telegram)
    install_telegram_units
    ;;
  discord)
    install_discord_units
    ;;
  *)
    die "Invalid component '$COMPONENT'. Expected all|telegram|discord."
    ;;
esac

systemd_user_reload
info "Installed systemd --user units for component: $COMPONENT"
