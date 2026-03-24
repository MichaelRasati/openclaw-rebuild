#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$ROOT_DIR/shared/lib.sh"
load_project_env

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  cat <<'EOF'
Usage: ./repair_all.sh
Runs repair flow for Telegram and Discord components, then validates all.
EOF
  exit 0
fi

info "Repairing Telegram main agent"
"$ROOT_DIR/scripts/repair_telegram_main_agent.sh"

info "Repairing Discord PDF subagent"
"$ROOT_DIR/scripts/repair_discord_pdf_subagent.sh"

"$ROOT_DIR/validate_all.sh"
info "Repair flow complete"
