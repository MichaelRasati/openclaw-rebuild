#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../shared/lib.sh"
load_project_env

FORCE=0
INSTALL_OPENCLAW=1
OPENCLAW_NPM_PREFIX="${OPENCLAW_NPM_PREFIX:-$HOME/.npm-global}"
export PATH="$OPENCLAW_NPM_PREFIX/bin:$PATH"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --force)
      FORCE=1
      shift
      ;;
    --skip-openclaw-install)
      INSTALL_OPENCLAW=0
      shift
      ;;
    --help|-h)
      cat <<'EOF'
Usage: scripts/bootstrap_telegram_main_agent.sh [--force] [--skip-openclaw-install]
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
chmod 600 "$OPENCLAW_ENV_FILE" "$OPENCLAW_SECRETS_FILE"
chmod 700 "$OPENCLAW_HOME"

if [[ "$INSTALL_OPENCLAW" -eq 1 ]] && ! command -v openclaw >/dev/null 2>&1; then
  require_cmd npm
  ensure_dir "$OPENCLAW_NPM_PREFIX"
  npm config set prefix "$OPENCLAW_NPM_PREFIX"
  if [[ -n "${OPENCLAW_VERSION:-}" ]]; then
    npm install -g "openclaw@${OPENCLAW_VERSION}"
  else
    npm install -g openclaw
  fi
fi

if ! command -v openclaw >/dev/null 2>&1; then
  die "OpenClaw CLI not found on PATH after install attempt (expected in $OPENCLAW_NPM_PREFIX/bin)"
fi

ensure_dir "$MAIN_WORKSPACE"
ensure_dir "$MAIN_WORKSPACE/scripts"
ensure_dir "$MAIN_WORKSPACE/.skills/gaming-leads"
ensure_dir "$MAIN_WORKSPACE/data/gaming_leads"
ensure_dir "$MAIN_WORKSPACE/logs"
ensure_dir "$OPENCLAW_HOME/browser/openclaw/user-data"

copy_seed_file() {
  local src="$1"
  local dst="$2"
  if [[ "$FORCE" -eq 1 || ! -f "$dst" ]]; then
    cp "$src" "$dst"
  fi
}

for file in "$PROJECT_ROOT/telegram_main_agent/workspace_seed/"*.md; do
  copy_seed_file "$file" "$MAIN_WORKSPACE/$(basename "$file")"
done

copy_file \
  "$PROJECT_ROOT/telegram_main_agent/scripts/gaming_leads.py" \
  "$MAIN_WORKSPACE/scripts/gaming_leads.py"
copy_file \
  "$PROJECT_ROOT/telegram_main_agent/skills/gaming-leads/SKILL.md" \
  "$MAIN_WORKSPACE/.skills/gaming-leads/SKILL.md"
copy_file \
  "$PROJECT_ROOT/telegram_main_agent/skills/gaming-leads/agent.py" \
  "$MAIN_WORKSPACE/.skills/gaming-leads/agent.py"

install_script_mode "$MAIN_WORKSPACE/scripts/gaming_leads.py"
install_script_mode "$MAIN_WORKSPACE/.skills/gaming-leads/agent.py"

ensure_python_venv \
  "$MAIN_WORKSPACE/.venv-gaming-leads" \
  "$PROJECT_ROOT/telegram_main_agent/requirements.txt"

"$SCRIPT_DIR/apply_workspace_profile.sh"
"$PROJECT_ROOT/shared/render_openclaw_config.sh"
"$SCRIPT_DIR/install_systemd_units.sh" --component telegram

systemd_user_enable_now openclaw-browser-openclaw.service
systemd_user_enable_now openclaw-gateway.service

"$SCRIPT_DIR/validate_telegram_main_agent.sh"
info "Telegram main agent bootstrap complete"
