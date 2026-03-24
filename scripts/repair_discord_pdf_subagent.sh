#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../shared/lib.sh"
load_project_env

RECREATE_VENV=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --recreate-venv)
      RECREATE_VENV=1
      shift
      ;;
    --help|-h)
      cat <<'EOF'
Usage: scripts/repair_discord_pdf_subagent.sh [--recreate-venv]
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
"$SCRIPT_DIR/check_dependencies.sh" --component discord

ensure_dir "$OPENCLAW_HOME"
cp "$PROJECT_ROOT/.env" "$OPENCLAW_ENV_FILE"
cp "$PROJECT_ROOT/secrets.env" "$OPENCLAW_SECRETS_FILE"
chmod 600 "$OPENCLAW_ENV_FILE" "$OPENCLAW_SECRETS_FILE"

if [[ "$RECREATE_VENV" -eq 1 ]]; then
  remove_if_exists "$DOCSVC_DIR/.venv"
fi

"$SCRIPT_DIR/bootstrap_discord_pdf_subagent.sh" --force
"$SCRIPT_DIR/reindex_discord_pdf_docs.sh"

systemd_user_restart docsvc.service
if systemd_unit_is_active openclaw-gateway.service; then
  systemd_user_restart openclaw-gateway.service
fi

"$SCRIPT_DIR/validate_discord_pdf_subagent.sh"
info "Discord PDF subagent repair complete"
