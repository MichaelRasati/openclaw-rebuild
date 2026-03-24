#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../shared/lib.sh"
load_project_env

OPENCLAW_NPM_PREFIX="${OPENCLAW_NPM_PREFIX:-$HOME/.npm-global}"
export PATH="$OPENCLAW_NPM_PREFIX/bin:$PATH"

failures=0

check_file() {
  local path="$1"
  if [[ -f "$path" ]]; then
    info "OK file: $path"
  else
    warn "Missing file: $path"
    failures=$((failures + 1))
  fi
}

check_file "$OPENCLAW_CONFIG_PATH"
check_file "$OPENCLAW_SECRETS_FILE"
check_file "$MAIN_WORKSPACE/scripts/gaming_leads.py"
check_file "$MAIN_WORKSPACE/.skills/gaming-leads/agent.py"
check_file "$MAIN_WORKSPACE/.venv-gaming-leads/bin/python"

if command -v openclaw >/dev/null 2>&1; then
  info "OpenClaw CLI found"
else
  warn "OpenClaw CLI missing from PATH"
  failures=$((failures + 1))
fi

if [[ -f "$OPENCLAW_SECRETS_FILE" ]]; then
  mode="$(file_mode "$OPENCLAW_SECRETS_FILE")"
  if (( 10#$mode > 600 )); then
    warn "secrets file mode too open: $mode (expected <= 600)"
    failures=$((failures + 1))
  else
    info "secrets file mode OK: $mode"
  fi
fi

if [[ -f "$OPENCLAW_CONFIG_PATH" ]]; then
  if jq -e '.bindings[] | select(.match.channel=="telegram" and .agentId=="main")' "$OPENCLAW_CONFIG_PATH" >/dev/null; then
    info "Config binding telegram -> main present"
  else
    warn "Config binding telegram -> main missing"
    failures=$((failures + 1))
  fi

  if jq -e '.channels.telegram.enabled == true' "$OPENCLAW_CONFIG_PATH" >/dev/null; then
    info "Telegram channel enabled in config"
  else
    warn "Telegram channel not enabled in config"
    failures=$((failures + 1))
  fi
fi

for unit in openclaw-browser-openclaw.service openclaw-gateway.service; do
  if systemd_unit_is_enabled "$unit"; then
    info "Unit enabled: $unit"
  else
    warn "Unit not enabled: $unit"
    failures=$((failures + 1))
  fi

  if systemd_unit_is_active "$unit"; then
    info "Unit active: $unit"
  else
    warn "Unit not active: $unit"
    print_recent_logs "$unit" 40
    failures=$((failures + 1))
  fi
done

if command -v ss >/dev/null 2>&1; then
  if ss -ltn "( sport = :$OPENCLAW_GATEWAY_PORT )" | grep -q LISTEN; then
    info "Gateway port listening: $OPENCLAW_GATEWAY_PORT"
  else
    warn "Gateway port not listening: $OPENCLAW_GATEWAY_PORT"
    failures=$((failures + 1))
  fi
fi

if [[ "$failures" -gt 0 ]]; then
  die "Telegram main agent validation failed ($failures issue(s))"
fi

info "Telegram main agent validation passed"
