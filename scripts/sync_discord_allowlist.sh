#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../shared/lib.sh"
load_project_env

GUILD_ID=""
TOKEN="${DISCORD_BOT_TOKEN:-}"
CONFIG_PATH="$OPENCLAW_CONFIG_PATH"
APPLY=0
INCLUDE_BOTS=0
OUT_FILE=""

usage() {
  cat <<'EOF'
Usage: scripts/sync_discord_allowlist.sh --guild-id <id> [--apply] [--include-bots] [--out <file>] [--token <bot_token>] [--config <openclaw.json>]
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --guild-id)
      GUILD_ID="${2:-}"
      shift 2
      ;;
    --token)
      TOKEN="${2:-}"
      shift 2
      ;;
    --config)
      CONFIG_PATH="${2:-}"
      shift 2
      ;;
    --apply)
      APPLY=1
      shift
      ;;
    --include-bots)
      INCLUDE_BOTS=1
      shift
      ;;
    --out)
      OUT_FILE="${2:-}"
      shift 2
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      die "Unknown argument: $1"
      ;;
  esac
done

[[ -n "$GUILD_ID" ]] || die "--guild-id is required"
[[ -n "$TOKEN" ]] || die "DISCORD_BOT_TOKEN missing (or pass --token)"
require_file "$CONFIG_PATH"
require_cmd curl
require_cmd jq

AUTH="$TOKEN"
if [[ "$AUTH" != Bot\ * ]]; then
  AUTH="Bot $AUTH"
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
jsonl="$tmp_dir/members.jsonl"
ids_file="$tmp_dir/ids.txt"

after=""
while :; do
  url="https://discord.com/api/v10/guilds/${GUILD_ID}/members?limit=1000"
  if [[ -n "$after" ]]; then
    url="${url}&after=${after}"
  fi

  body="$tmp_dir/body.json"
  code="$(curl -sS -o "$body" -w "%{http_code}" -H "Authorization: $AUTH" "$url")"

  if [[ "$code" == "429" ]]; then
    sleep "$(jq -r '.retry_after // 1' "$body" 2>/dev/null || echo 1)"
    continue
  fi
  [[ "$code" == "200" ]] || die "Discord API error HTTP $code"

  count="$(jq 'length' "$body")"
  if [[ "$count" -eq 0 ]]; then
    break
  fi

  jq -c '.[]' "$body" >> "$jsonl"
  if [[ "$count" -lt 1000 ]]; then
    break
  fi

  after="$(jq -r '.[-1].user.id // empty' "$body")"
  [[ -n "$after" ]] || break
done

[[ -s "$jsonl" ]] || die "No members returned (check intents/permissions/guild ID)"

if [[ "$INCLUDE_BOTS" -eq 1 ]]; then
  jq -r '.user.id' "$jsonl" | sed '/^$/d' | sort -u > "$ids_file"
else
  jq -r 'select((.user.bot // false) | not) | .user.id' "$jsonl" | sed '/^$/d' | sort -u > "$ids_file"
fi

ids_json="$(jq -Rsc 'split("\n") | map(select(length>0))' "$ids_file")"
count="$(jq 'length' <<<"$ids_json")"
info "Fetched allowlist candidates: $count"

if [[ -n "$OUT_FILE" ]]; then
  printf '%s\n' "$ids_json" > "$OUT_FILE"
  info "Wrote ids json: $OUT_FILE"
fi

if [[ "$APPLY" -eq 1 ]]; then
  backup="${CONFIG_PATH}.bak.$(date +%Y%m%d-%H%M%S)"
  cp "$CONFIG_PATH" "$backup"
  jq --argjson ids "$ids_json" '
    .channels.discord.allowFrom =
      ((.channels.discord.allowFrom // []) + $ids | map(tostring) | unique)
  ' "$CONFIG_PATH" > "$tmp_dir/openclaw.json"
  cp "$tmp_dir/openclaw.json" "$CONFIG_PATH"
  chmod 600 "$CONFIG_PATH"
  info "Updated .channels.discord.allowFrom in $CONFIG_PATH"
fi
