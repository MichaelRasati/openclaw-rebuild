#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../shared/lib.sh"
load_project_env

TARGET="${OPENCLAW_HOME}/cron/jobs.json"
SOURCE="${PROJECT_ROOT}/shared/cron/jobs.example.json"

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  cat <<'EOF'
Usage: scripts/install_cron_jobs.sh [--force]
Installs optional sanitized cron template into ~/.openclaw/cron/jobs.json.
EOF
  exit 0
fi

FORCE=0
if [[ "${1:-}" == "--force" ]]; then
  FORCE=1
fi

require_file "$SOURCE"
ensure_dir "$(dirname "$TARGET")"

if [[ -f "$TARGET" && "$FORCE" -ne 1 ]]; then
  die "Target exists: $TARGET (use --force to overwrite)"
fi

cp "$SOURCE" "$TARGET"
chmod 600 "$TARGET"
info "Installed optional cron template at $TARGET"
