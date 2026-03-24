#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$ROOT_DIR/shared/lib.sh"

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  cat <<'EOF'
Usage: ./installer.sh
Interactive installer:
1) collects non-personal + personal profile values
2) writes .env and optionally secrets.env
3) installs shell integration block (optional)
4) bootstraps OpenClaw + Telegram main + Discord docs stack
5) validates services and indexing
EOF
  exit 0
fi

ensure_project_env_files() {
  [[ -f "$ROOT_DIR/.env" ]] || cp "$ROOT_DIR/.env.example" "$ROOT_DIR/.env"
  [[ -f "$ROOT_DIR/secrets.env" ]] || cp "$ROOT_DIR/secrets.env.example" "$ROOT_DIR/secrets.env"
  chmod 600 "$ROOT_DIR/secrets.env"
}

set_kv() {
  local file="$1"
  local key="$2"
  local value="$3"
  local style="${4:-double}"
  local line
  local escaped="$value"

  case "$style" in
    double)
      escaped="${escaped//\\/\\\\}"
      escaped="${escaped//\"/\\\"}"
      line="$key=\"$escaped\""
      ;;
    single)
      line="$key='$escaped'"
      ;;
    raw)
      line="$key=$escaped"
      ;;
    *)
      die "Unknown style '$style' for set_kv"
      ;;
  esac

  local tmp
  tmp="$(mktemp)"
  awk -v k="$key" -v newline="$line" '
    BEGIN { done=0 }
    $0 ~ ("^" k "=") { print newline; done=1; next }
    { print }
    END { if (!done) print newline }
  ' "$file" > "$tmp"
  cp "$tmp" "$file"
  rm -f "$tmp"
}

prompt() {
  local label="$1"
  local default="$2"
  local out
  read -r -p "$label [$default]: " out
  if [[ -z "$out" ]]; then
    printf '%s' "$default"
  else
    printf '%s' "$out"
  fi
}

prompt_yes_no() {
  local label="$1"
  local default="$2"
  local out
  read -r -p "$label [$default]: " out
  out="${out:-$default}"
  case "${out,,}" in
    y|yes) return 0 ;;
    n|no) return 1 ;;
    *) return 1 ;;
  esac
}

prompt_secret() {
  local label="$1"
  local out
  read -r -s -p "$label: " out
  echo
  printf '%s' "$out"
}

csv_to_json_array() {
  local csv="$1"
  if [[ -z "$csv" ]]; then
    echo "[]"
    return
  fi
  printf '%s' "$csv" \
    | tr ',' '\n' \
    | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' \
    | sed '/^$/d' \
    | jq -Rsc 'split("\n") | map(select(length>0))'
}

ensure_project_env_files
load_project_env
require_cmd jq

info "OpenClaw interactive installer"

openclaw_home="$(prompt "OpenClaw home directory" "${OPENCLAW_HOME:-$HOME/.openclaw}")"
npm_prefix_default="${OPENCLAW_NPM_PREFIX:-$HOME/.npm-global}"
if [[ -f "$HOME/.bashrc" ]] && grep -q '\.npm-global/bin' "$HOME/.bashrc"; then
  npm_prefix_default="${HOME}/.npm-global"
fi
openclaw_npm_prefix="$(prompt "OpenClaw npm global prefix" "$npm_prefix_default")"

gateway_port="$(prompt "Gateway port" "${OPENCLAW_GATEWAY_PORT:-18789}")"
browser_port="$(prompt "Browser CDP port" "${OPENCLAW_BROWSER_PORT:-18800}")"
docsvc_port="$(prompt "Docsvc port" "${DOCSVC_PORT:-7777}")"

user_name="$(prompt "User full name" "${USER_NAME:-REPLACE_USER_NAME}")"
user_short_name="$(prompt "User short name" "${USER_SHORT_NAME:-REPLACE_USER_SHORT_NAME}")"
primary_email="$(prompt "Primary email" "${PRIMARY_EMAIL:-REPLACE_PRIMARY_EMAIL}")"
user_timezone="$(prompt "Timezone" "${USER_TIMEZONE:-America/Denver}")"
default_weather_location="$(prompt "Default weather location" "${DEFAULT_WEATHER_LOCATION:-REPLACE_WEATHER_LOCATION}")"

tele_allow_default="REPLACE_TELEGRAM_USER_ID"
if jq -e . >/dev/null 2>&1 <<<"${TELEGRAM_ALLOW_FROM_JSON:-}"; then
  tele_allow_default="$(jq -r '.[0] // "REPLACE_TELEGRAM_USER_ID"' <<<"${TELEGRAM_ALLOW_FROM_JSON:-[]}")"
fi
telegram_user_id="$(prompt "Telegram allowlist user ID" "$tele_allow_default")"

discord_allow_default="REPLACE_DISCORD_USER_ID"
if jq -e . >/dev/null 2>&1 <<<"${DISCORD_ALLOW_FROM_JSON:-}"; then
  discord_allow_default="$(jq -r 'join(",") // "REPLACE_DISCORD_USER_ID"' <<<"${DISCORD_ALLOW_FROM_JSON:-[]}")"
fi
discord_user_ids_csv="$(prompt "Discord allowlist user IDs (comma-separated)" "$discord_allow_default")"

main_model="$(prompt "Main agent model" "${MAIN_AGENT_MODEL:-openrouter/stepfun/step-3.5-flash:free}")"
docs_model="$(prompt "Docs agent model" "${DOCS_AGENT_MODEL:-openrouter/stepfun/step-3.5-flash:free}")"
heartbeat_model="$(prompt "Heartbeat model" "${HEARTBEAT_MODEL:-or/stepfun/step-3.5-flash:free}")"

docs_repo_url="$(prompt "Docs git repo URL (optional)" "${DOCS_REPO_URL:-git@github-docs:YOUR_ORG/YOUR_DOCS_REPO.git}")"
docs_repo_branch="$(prompt "Docs git branch" "${DOCS_REPO_BRANCH:-main}")"
docs_git_remote="$(prompt "Docs git remote" "${DOCS_GIT_REMOTE:-origin}")"
docs_index_interval="$(prompt "Docs index interval minutes" "${DOCS_INDEX_INTERVAL_MINUTES:-30}")"

tele_json="$(jq -cn --arg id "$telegram_user_id" '[ $id ]')"
discord_json="$(csv_to_json_array "$discord_user_ids_csv")"

set_kv "$ROOT_DIR/.env" "OPENCLAW_HOME" "$openclaw_home" double
set_kv "$ROOT_DIR/.env" "OPENCLAW_STATE_DIR" "$openclaw_home" double
set_kv "$ROOT_DIR/.env" "OPENCLAW_CONFIG_PATH" "$openclaw_home/openclaw.json" double
set_kv "$ROOT_DIR/.env" "OPENCLAW_SECRETS_FILE" "$openclaw_home/secrets.env" double
set_kv "$ROOT_DIR/.env" "OPENCLAW_NPM_PREFIX" "$openclaw_npm_prefix" double
set_kv "$ROOT_DIR/.env" "OPENCLAW_GATEWAY_PORT" "$gateway_port" double
set_kv "$ROOT_DIR/.env" "OPENCLAW_BROWSER_PORT" "$browser_port" double
set_kv "$ROOT_DIR/.env" "DOCSVC_PORT" "$docsvc_port" double
set_kv "$ROOT_DIR/.env" "MAIN_AGENT_MODEL" "$main_model" double
set_kv "$ROOT_DIR/.env" "DOCS_AGENT_MODEL" "$docs_model" double
set_kv "$ROOT_DIR/.env" "HEARTBEAT_MODEL" "$heartbeat_model" double
set_kv "$ROOT_DIR/.env" "TELEGRAM_ALLOW_FROM_JSON" "$tele_json" single
set_kv "$ROOT_DIR/.env" "DISCORD_ALLOW_FROM_JSON" "$discord_json" single
set_kv "$ROOT_DIR/.env" "DOCS_REPO_URL" "$docs_repo_url" double
set_kv "$ROOT_DIR/.env" "DOCS_REPO_BRANCH" "$docs_repo_branch" double
set_kv "$ROOT_DIR/.env" "DOCS_GIT_REMOTE" "$docs_git_remote" double
set_kv "$ROOT_DIR/.env" "DOCS_INDEX_INTERVAL_MINUTES" "$docs_index_interval" double
set_kv "$ROOT_DIR/.env" "USER_NAME" "$user_name" double
set_kv "$ROOT_DIR/.env" "USER_SHORT_NAME" "$user_short_name" double
set_kv "$ROOT_DIR/.env" "PRIMARY_EMAIL" "$primary_email" double
set_kv "$ROOT_DIR/.env" "USER_TIMEZONE" "$user_timezone" double
set_kv "$ROOT_DIR/.env" "DEFAULT_WEATHER_LOCATION" "$default_weather_location" double

if prompt_yes_no "Enter secrets now" "n"; then
  gateway_token="$(prompt_secret "OPENCLAW_GATEWAY_TOKEN (leave blank to auto-generate)")"
  if [[ -z "$gateway_token" ]]; then
    if command -v openssl >/dev/null 2>&1; then
      gateway_token="$(openssl rand -hex 32)"
    else
      gateway_token="$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')"
    fi
    info "Generated OPENCLAW_GATEWAY_TOKEN"
  fi
  telegram_token="$(prompt_secret "TELEGRAM_BOT_TOKEN")"
  discord_token="$(prompt_secret "DISCORD_BOT_TOKEN")"
  openrouter_key="$(prompt_secret "OPENROUTER_API_KEY (optional)")"
  openai_key="$(prompt_secret "OPENAI_API_KEY (optional)")"
  youtube_key="$(prompt_secret "YOUTUBE_API_KEY (optional, for /gaming-leads)")"

  [[ -n "$gateway_token" ]] && set_kv "$ROOT_DIR/secrets.env" "OPENCLAW_GATEWAY_TOKEN" "$gateway_token" double
  [[ -n "$telegram_token" ]] && set_kv "$ROOT_DIR/secrets.env" "TELEGRAM_BOT_TOKEN" "$telegram_token" double
  [[ -n "$discord_token" ]] && set_kv "$ROOT_DIR/secrets.env" "DISCORD_BOT_TOKEN" "$discord_token" double
  [[ -n "$openrouter_key" ]] && set_kv "$ROOT_DIR/secrets.env" "OPENROUTER_API_KEY" "$openrouter_key" double
  [[ -n "$openai_key" ]] && set_kv "$ROOT_DIR/secrets.env" "OPENAI_API_KEY" "$openai_key" double
  [[ -n "$youtube_key" ]] && set_kv "$ROOT_DIR/secrets.env" "YOUTUBE_API_KEY" "$youtube_key" double
fi

chmod 600 "$ROOT_DIR/secrets.env"
info "Wrote .env and secrets.env"

if prompt_yes_no "Install/update ~/.bashrc OpenClaw integration block" "y"; then
  "$ROOT_DIR/scripts/install_shell_integration.sh"
fi

if prompt_yes_no "Run full bootstrap now" "y"; then
  "$ROOT_DIR/bootstrap_all.sh"
  if prompt_yes_no "Run validation now" "y"; then
    "$ROOT_DIR/validate_all.sh"
  fi
else
  info "Skipping bootstrap. Run ./bootstrap_all.sh when ready."
fi
