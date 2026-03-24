#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$ROOT_DIR/shared/lib.sh"
load_project_env

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  cat <<'EOF'
Usage: ./bootstrap_all.sh
Runs full bootstrap for Telegram main agent + Discord PDF subagent.
Requires .env and secrets.env in project root.
EOF
  exit 0
fi

require_file "$ROOT_DIR/.env"
require_file "$ROOT_DIR/secrets.env"

info "Bootstrapping shared dependencies and both agents"
"$ROOT_DIR/scripts/check_dependencies.sh" --component all

"$ROOT_DIR/scripts/bootstrap_telegram_main_agent.sh"
"$ROOT_DIR/scripts/bootstrap_discord_pdf_subagent.sh"

"$ROOT_DIR/validate_all.sh"
info "Bootstrap complete"
