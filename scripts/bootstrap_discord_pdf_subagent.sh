#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../shared/lib.sh"
load_project_env

FORCE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --force)
      FORCE=1
      shift
      ;;
    --help|-h)
      cat <<'EOF'
Usage: scripts/bootstrap_discord_pdf_subagent.sh [--force]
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

ensure_dir "$DOCS_WORKSPACE"
ensure_dir "$DOCSVC_DIR"
ensure_dir "$DOCS_ROOT"
ensure_dir "$OPENCLAW_HOME/extensions/docsearch"

copy_seed_file() {
  local src="$1"
  local dst="$2"
  if [[ "$FORCE" -eq 1 || ! -f "$dst" ]]; then
    cp "$src" "$dst"
  fi
}

for file in "$PROJECT_ROOT/discord_pdf_subagent/workspace_seed/"*.md; do
  copy_seed_file "$file" "$DOCS_WORKSPACE/$(basename "$file")"
done

copy_file "$PROJECT_ROOT/discord_pdf_subagent/docsvc/docsvc.py" "$DOCSVC_DIR/docsvc.py"
copy_file "$PROJECT_ROOT/discord_pdf_subagent/docsvc/index_pdfs.py" "$DOCSVC_DIR/index_pdfs.py"
copy_file "$PROJECT_ROOT/discord_pdf_subagent/docsvc/sync_and_index.sh" "$DOCSVC_DIR/sync_and_index.sh"
copy_file "$PROJECT_ROOT/discord_pdf_subagent/docsvc/requirements.txt" "$DOCSVC_DIR/requirements.txt"
install_script_mode "$DOCSVC_DIR/sync_and_index.sh"

copy_file "$PROJECT_ROOT/discord_pdf_subagent/openclaw_extensions/docsearch/index.ts" "$OPENCLAW_HOME/extensions/docsearch/index.ts"
copy_file "$PROJECT_ROOT/discord_pdf_subagent/openclaw_extensions/docsearch/openclaw.plugin.json" "$OPENCLAW_HOME/extensions/docsearch/openclaw.plugin.json"

if [[ ! -f "$DOCS_ROOT/Internal_URLs.json5" ]]; then
  copy_file "$PROJECT_ROOT/discord_pdf_subagent/docs_seed/Internal_URLs.json5.example" "$DOCS_ROOT/Internal_URLs.json5"
fi

if [[ -n "${DOCS_REPO_URL:-}" && "$DOCS_REPO_URL" != *"YOUR_ORG"* && "$DOCS_REPO_URL" != *"REPLACE"* ]]; then
  DOCS_REPO_BRANCH="${DOCS_REPO_BRANCH:-main}"
  DOCS_GIT_REMOTE="${DOCS_GIT_REMOTE:-origin}"
  if [[ -d "$DOCS_ROOT/.git" ]]; then
    git -C "$DOCS_ROOT" fetch "$DOCS_GIT_REMOTE" "$DOCS_REPO_BRANCH"
    if git -C "$DOCS_ROOT" rev-parse --verify "$DOCS_REPO_BRANCH" >/dev/null 2>&1; then
      git -C "$DOCS_ROOT" checkout "$DOCS_REPO_BRANCH"
    else
      git -C "$DOCS_ROOT" checkout -B "$DOCS_REPO_BRANCH" "${DOCS_GIT_REMOTE}/${DOCS_REPO_BRANCH}"
    fi
    git -C "$DOCS_ROOT" merge --ff-only "${DOCS_GIT_REMOTE}/${DOCS_REPO_BRANCH}"
  elif [[ -z "$(find "$DOCS_ROOT" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ]]; then
    git clone --branch "$DOCS_REPO_BRANCH" "$DOCS_REPO_URL" "$DOCS_ROOT"
  else
    warn "DOCS_REPO_URL is set but $DOCS_ROOT is non-empty and not a git repo; skipping clone."
  fi
fi

ensure_python_venv \
  "$DOCSVC_DIR/.venv" \
  "$DOCSVC_DIR/requirements.txt"

DOCS_ROOT="$DOCS_ROOT" DOCS_INDEX_DB="$DOCS_INDEX_DB" \
  "$DOCSVC_DIR/.venv/bin/python" "$DOCSVC_DIR/index_pdfs.py"

"$SCRIPT_DIR/install_systemd_units.sh" --component discord

if systemctl --user list-unit-files | grep -q '^docs-sync-index\.timer'; then
  systemd_user_disable_now docs-sync-index.timer
fi
if systemctl --user list-unit-files | grep -q '^docs-sync-index\.service'; then
  systemd_user_disable_now docs-sync-index.service
fi

systemd_user_enable_now docsvc.service
systemd_user_enable_now docs-index.timer
systemctl --user start docs-index.service

if systemd_unit_is_active openclaw-gateway.service; then
  systemd_user_restart openclaw-gateway.service
fi

"$SCRIPT_DIR/validate_discord_pdf_subagent.sh"
info "Discord PDF subagent bootstrap complete"
