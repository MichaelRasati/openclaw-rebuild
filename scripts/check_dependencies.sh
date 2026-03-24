#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../shared/lib.sh"
load_project_env

COMPONENT="all"
REQUIRE_CHROME="${REQUIRE_CHROME:-0}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --component)
      COMPONENT="${2:-all}"
      shift 2
      ;;
    --require-chrome)
      REQUIRE_CHROME=1
      shift
      ;;
    --help|-h)
      cat <<'EOF'
Usage: scripts/check_dependencies.sh [--component all|telegram|discord] [--require-chrome]
EOF
      exit 0
      ;;
    *)
      die "Unknown argument: $1"
      ;;
  esac
done

missing=0
warn_count=0

check_cmd() {
  local cmd="$1"
  local label="${2:-$1}"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    warn "Missing dependency: $label ($cmd)"
    missing=$((missing + 1))
  else
    info "Found dependency: $label ($cmd)"
  fi
}

check_optional_cmd() {
  local cmd="$1"
  local label="${2:-$1}"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    warn "Optional dependency missing: $label ($cmd)"
    warn_count=$((warn_count + 1))
  else
    info "Found optional dependency: $label ($cmd)"
  fi
}

check_cmd bash
check_cmd jq
check_cmd systemctl
check_cmd python3
check_cmd git
check_cmd curl
check_cmd sqlite3
check_cmd envsubst "gettext envsubst"

if [[ "$COMPONENT" == "all" || "$COMPONENT" == "telegram" ]]; then
  check_cmd node
  check_cmd npm
  check_optional_cmd openclaw "OpenClaw CLI"
fi

if [[ "$COMPONENT" == "all" || "$COMPONENT" == "discord" ]]; then
  check_optional_cmd uvicorn
fi

if [[ "$REQUIRE_CHROME" == "1" ]]; then
  check_cmd google-chrome-stable "Google Chrome Stable"
else
  check_optional_cmd google-chrome-stable "Google Chrome Stable"
fi

if [[ "$missing" -gt 0 ]]; then
  die "Dependency check failed: missing=$missing optional_missing=$warn_count"
fi

info "Dependency check passed (optional missing: $warn_count)"
