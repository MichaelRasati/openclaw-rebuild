#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../shared/lib.sh"
load_project_env

RECREATE_VENV=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --recreate-venv)
      RECREATE_VENV=1
      shift
      ;;
    --help|-h)
      cat <<'EOF'
Usage: scripts/repair_telegram_main_agent.sh [--recreate-venv]
EOF
      exit 0
      ;;
    *)
      die "Unknown argument: $1"
      ;;
  esac
done

require_file "$PROJECT_ROOT/.env"
require_file "$PROJECT_ROOT/secrets.env"
"$SCRIPT_DIR/check_dependencies.sh" --component telegram

ensure_dir "$OPENCLAW_HOME"
cp "$PROJECT_ROOT/.env" "$OPENCLAW_ENV_FILE"
cp "$PROJECT_ROOT/secrets.env" "$OPENCLAW_SECRETS_FILE"
chmod 700 "$OPENCLAW_HOME"
chmod 600 "$OPENCLAW_ENV_FILE" "$OPENCLAW_SECRETS_FILE"

if [[ "$RECREATE_VENV" -eq 1 ]]; then
  remove_if_exists "$MAIN_WORKSPACE/.venv-gaming-leads"
fi

"$SCRIPT_DIR/bootstrap_telegram_main_agent.sh" --force --skip-openclaw-install

systemd_user_restart openclaw-browser-openclaw.service
systemd_user_restart openclaw-gateway.service

"$SCRIPT_DIR/validate_telegram_main_agent.sh"
info "Telegram main agent repair complete"
