#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../shared/lib.sh"
load_project_env

MAIN_WORKSPACE="${MAIN_WORKSPACE:-$OPENCLAW_HOME/workspace}"

escape_sed_replacement() {
  local value="$1"
  value="${value//\\/\\\\}"
  value="${value//&/\\&}"
  printf '%s' "$value"
}

replace_placeholder() {
  local file="$1"
  local placeholder="$2"
  local value="$3"

  [[ -f "$file" ]] || return 0
  [[ -n "$value" ]] || return 0
  [[ "$value" == REPLACE_* ]] && return 0

  local escaped
  escaped="$(escape_sed_replacement "$value")"
  sed -i "s|$placeholder|$escaped|g" "$file"
}

FILES=(
  "$MAIN_WORKSPACE/USER.md"
  "$MAIN_WORKSPACE/MEMORY.md"
  "$MAIN_WORKSPACE/SOUL.md"
  "$MAIN_WORKSPACE/EMAIL_BLUF.md"
)

for file in "${FILES[@]}"; do
  replace_placeholder "$file" "REPLACE_USER_NAME" "${USER_NAME:-}"
  replace_placeholder "$file" "REPLACE_USER_SHORT_NAME" "${USER_SHORT_NAME:-}"
  replace_placeholder "$file" "REPLACE_PRIMARY_EMAIL" "${PRIMARY_EMAIL:-}"
  replace_placeholder "$file" "REPLACE_TIMEZONE" "${USER_TIMEZONE:-}"
  replace_placeholder "$file" "REPLACE_WEATHER_LOCATION" "${DEFAULT_WEATHER_LOCATION:-}"
done

info "Applied workspace profile placeholders in $MAIN_WORKSPACE"
