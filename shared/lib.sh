#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SYSTEMD_USER_DIR="${SYSTEMD_USER_DIR:-$HOME/.config/systemd/user}"

log() {
  printf '[%s] %s\n' "$1" "$2"
}

info() {
  log "INFO" "$1"
}

warn() {
  log "WARN" "$1"
}

die() {
  log "ERROR" "$1"
  exit 1
}

require_cmd() {
  local cmd="$1"
  command -v "$cmd" >/dev/null 2>&1 || die "Missing required command: $cmd"
}

require_file() {
  local path="$1"
  [[ -f "$path" ]] || die "Missing required file: $path"
}

ensure_dir() {
  local path="$1"
  mkdir -p "$path"
}

load_project_env() {
  local env_file="$PROJECT_ROOT/.env"
  local secrets_file="$PROJECT_ROOT/secrets.env"

  if [[ -f "$env_file" ]]; then
    # shellcheck disable=SC1090
    source "$env_file"
  fi
  if [[ -f "$secrets_file" ]]; then
    # shellcheck disable=SC1090
    source "$secrets_file"
  fi

  OPENCLAW_HOME="${OPENCLAW_HOME:-$HOME/.openclaw}"
  OPENCLAW_STATE_DIR="${OPENCLAW_STATE_DIR:-$OPENCLAW_HOME}"
  OPENCLAW_CONFIG_PATH="${OPENCLAW_CONFIG_PATH:-$OPENCLAW_HOME/openclaw.json}"
  OPENCLAW_ENV_FILE="${OPENCLAW_ENV_FILE:-$OPENCLAW_HOME/.env}"
  OPENCLAW_SECRETS_FILE="${OPENCLAW_SECRETS_FILE:-$OPENCLAW_HOME/secrets.env}"
  MAIN_WORKSPACE="${MAIN_WORKSPACE:-$OPENCLAW_HOME/workspace}"
  DOCS_WORKSPACE="${DOCS_WORKSPACE:-$OPENCLAW_HOME/workspace-docs}"
  DOCSVC_DIR="${DOCSVC_DIR:-$DOCS_WORKSPACE/docsvc}"
  DOCS_ROOT="${DOCS_ROOT:-$DOCS_WORKSPACE/docs}"
  DOCS_INDEX_DB="${DOCS_INDEX_DB:-$DOCSVC_DIR/index.sqlite}"
  DOCS_INDEX_INTERVAL_MINUTES="${DOCS_INDEX_INTERVAL_MINUTES:-30}"
  OPENCLAW_GATEWAY_PORT="${OPENCLAW_GATEWAY_PORT:-18789}"
  OPENCLAW_BROWSER_PORT="${OPENCLAW_BROWSER_PORT:-18800}"
  DOCSVC_PORT="${DOCSVC_PORT:-7777}"

  export OPENCLAW_HOME OPENCLAW_STATE_DIR OPENCLAW_CONFIG_PATH OPENCLAW_ENV_FILE OPENCLAW_SECRETS_FILE
  export MAIN_WORKSPACE DOCS_WORKSPACE DOCSVC_DIR DOCS_ROOT DOCS_INDEX_DB DOCS_INDEX_INTERVAL_MINUTES
  export OPENCLAW_GATEWAY_PORT OPENCLAW_BROWSER_PORT DOCSVC_PORT
}

write_file_mode() {
  local mode="$1"
  local path="$2"
  chmod "$mode" "$path"
}

copy_file() {
  local src="$1"
  local dst="$2"
  ensure_dir "$(dirname "$dst")"
  cp "$src" "$dst"
}

ensure_secret_permissions() {
  local path="$1"
  if [[ -f "$path" ]]; then
    chmod 600 "$path"
  fi
}

require_env_var() {
  local key="$1"
  [[ -n "${!key:-}" ]] || die "Missing required environment variable: $key"
}

require_any_cmd() {
  local available=1
  local cmd
  for cmd in "$@"; do
    if command -v "$cmd" >/dev/null 2>&1; then
      available=0
      break
    fi
  done
  [[ "$available" -eq 0 ]] || die "Missing required command (any of): $*"
}

ensure_user_systemd_dir() {
  ensure_dir "$SYSTEMD_USER_DIR"
}

install_systemd_file() {
  local src="$1"
  local dst="$2"
  ensure_user_systemd_dir
  ensure_dir "$(dirname "$dst")"
  cp "$src" "$dst"
}

render_template_to_file() {
  local src="$1"
  local dst="$2"
  ensure_dir "$(dirname "$dst")"
  envsubst <"$src" >"$dst"
}

systemd_unit_is_enabled() {
  local unit="$1"
  systemctl --user is-enabled "$unit" >/dev/null 2>&1
}

systemd_unit_is_active() {
  local unit="$1"
  systemctl --user is-active "$unit" >/dev/null 2>&1
}

print_systemd_status() {
  local unit="$1"
  systemctl --user --no-pager --full status "$unit" || true
}

print_recent_logs() {
  local unit="$1"
  local lines="${2:-50}"
  journalctl --user -u "$unit" --no-pager -n "$lines" || true
}

file_mode() {
  local path="$1"
  stat -c '%a' "$path"
}

assert_mode_max() {
  local path="$1"
  local max_mode="$2"
  local mode
  mode="$(file_mode "$path")"
  if (( 10#$mode > 10#$max_mode )); then
    die "Permissions too open on $path (mode $mode, expected <= $max_mode)"
  fi
}

ensure_python_venv() {
  local venv_dir="$1"
  local requirements_file="$2"
  require_cmd python3
  python3 -m venv "$venv_dir"
  "$venv_dir/bin/pip" install --upgrade pip setuptools wheel
  "$venv_dir/bin/pip" install -r "$requirements_file"
}

copy_dir_contents() {
  local src="$1"
  local dst="$2"
  ensure_dir "$dst"
  cp -R "$src"/. "$dst"/
}

install_script_mode() {
  local path="$1"
  chmod 750 "$path"
}

remove_if_exists() {
  local path="$1"
  if [[ -e "$path" ]]; then
    rm -rf "$path"
  fi
}

systemd_user_reload() {
  systemctl --user daemon-reload
}

systemd_user_enable_now() {
  local unit="$1"
  systemctl --user enable --now "$unit"
}

systemd_user_restart() {
  local unit="$1"
  systemctl --user restart "$unit"
}

systemd_user_disable_now() {
  local unit="$1"
  systemctl --user disable --now "$unit" || true
}

json_array_or_die() {
  local value="$1"
  local name="$2"
  if ! jq -e 'type=="array"' >/dev/null 2>&1 <<<"$value"; then
    die "$name must be a valid JSON array string. Got: $value"
  fi
}
