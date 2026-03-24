#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$ROOT_DIR/shared/lib.sh"
load_project_env

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  cat <<'EOF'
Usage: ./validate_all.sh
Validates shared config/secrets plus Telegram and Discord component health.
EOF
  exit 0
fi

failures=0

check_env_key() {
  local file="$1"
  local key="$2"
  local raw
  raw="$(awk -F= -v k="$key" '$1==k{print substr($0, index($0, $2)); exit}' "$file" 2>/dev/null || true)"
  raw="${raw%\"}"
  raw="${raw#\"}"
  raw="${raw%\'}"
  raw="${raw#\'}"
  if [[ -z "$raw" || "$raw" == REPLACE* || "$raw" == *"REPLACE_"* ]]; then
    warn "Missing or placeholder value for $key in $file"
    failures=$((failures + 1))
  else
    info "Key present: $key"
  fi
}

read_env_key_raw() {
  local file="$1"
  local key="$2"
  local raw
  raw="$(awk -F= -v k="$key" '$1==k{print substr($0, index($0, $2)); exit}' "$file" 2>/dev/null || true)"
  raw="${raw%\"}"
  raw="${raw#\"}"
  raw="${raw%\'}"
  raw="${raw#\'}"
  printf '%s' "$raw"
}

if [[ -f "$OPENCLAW_SECRETS_FILE" ]]; then
  mode="$(file_mode "$OPENCLAW_SECRETS_FILE")"
  if (( 10#$mode > 600 )); then
    warn "Secrets permissions too open ($OPENCLAW_SECRETS_FILE mode=$mode)"
    failures=$((failures + 1))
  else
    info "Secrets permissions OK ($OPENCLAW_SECRETS_FILE mode=$mode)"
  fi
else
  warn "Missing secrets file at $OPENCLAW_SECRETS_FILE"
  failures=$((failures + 1))
fi

if [[ -f "$OPENCLAW_SECRETS_FILE" ]]; then
  for key in OPENCLAW_GATEWAY_TOKEN TELEGRAM_BOT_TOKEN DISCORD_BOT_TOKEN; do
    check_env_key "$OPENCLAW_SECRETS_FILE" "$key"
  done

  or_key="$(read_env_key_raw "$OPENCLAW_SECRETS_FILE" OPENROUTER_API_KEY)"
  oa_key="$(read_env_key_raw "$OPENCLAW_SECRETS_FILE" OPENAI_API_KEY)"
  if [[ ( -z "$or_key" || "$or_key" == REPLACE* || "$or_key" == *"REPLACE_"* ) && ( -z "$oa_key" || "$oa_key" == REPLACE* || "$oa_key" == *"REPLACE_"* ) ]]; then
    warn "No provider key configured (set OPENROUTER_API_KEY or OPENAI_API_KEY, or complete OpenAI-Codex OAuth separately)"
    failures=$((failures + 1))
  else
    info "Provider credential path present (key and/or OAuth flow)"
  fi
fi

if ! "$ROOT_DIR/scripts/validate_telegram_main_agent.sh"; then
  failures=$((failures + 1))
fi

if ! "$ROOT_DIR/scripts/validate_discord_pdf_subagent.sh"; then
  failures=$((failures + 1))
fi

if [[ "$failures" -gt 0 ]]; then
  die "validate_all failed ($failures failing validation block(s))"
fi

info "All validations passed"
