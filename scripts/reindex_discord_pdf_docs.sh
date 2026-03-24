#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../shared/lib.sh"
load_project_env

SKIP_SYNC=0
RESTART_DOCSVC=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-sync)
      SKIP_SYNC=1
      shift
      ;;
    --no-restart)
      RESTART_DOCSVC=0
      shift
      ;;
    --help|-h)
      cat <<'EOF'
Usage: scripts/reindex_discord_pdf_docs.sh [--skip-sync] [--no-restart]
EOF
      exit 0
      ;;
    *)
      die "Unknown argument: $1"
      ;;
  esac
done

require_file "$DOCSVC_DIR/index_pdfs.py"
require_file "$DOCSVC_DIR/sync_and_index.sh"
require_file "$DOCSVC_DIR/.venv/bin/python"

if [[ "$SKIP_SYNC" -eq 1 ]]; then
  DOCS_ROOT="$DOCS_ROOT" DOCS_INDEX_DB="$DOCS_INDEX_DB" \
    "$DOCSVC_DIR/.venv/bin/python" "$DOCSVC_DIR/index_pdfs.py"
else
  DOCS_WORKSPACE="$DOCS_WORKSPACE" \
  DOCS_ROOT="$DOCS_ROOT" \
  DOCS_INDEX_DB="$DOCS_INDEX_DB" \
  DOCS_GIT_REMOTE="${DOCS_GIT_REMOTE:-origin}" \
  DOCS_GIT_BRANCH="${DOCS_REPO_BRANCH:-main}" \
  "$DOCSVC_DIR/sync_and_index.sh"
fi

if [[ "$RESTART_DOCSVC" -eq 1 ]] && systemctl --user is-enabled docsvc.service >/dev/null 2>&1; then
  systemd_user_restart docsvc.service
fi

if command -v sqlite3 >/dev/null 2>&1 && [[ -f "$DOCS_INDEX_DB" ]]; then
  docs_count="$(sqlite3 "$DOCS_INDEX_DB" 'select count(*) from docs_meta;' 2>/dev/null || echo "0")"
  fts_count="$(sqlite3 "$DOCS_INDEX_DB" 'select count(*) from docs_fts;' 2>/dev/null || echo "0")"
  info "Reindex complete (docs_meta=$docs_count docs_fts=$fts_count)"
else
  info "Reindex complete"
fi
