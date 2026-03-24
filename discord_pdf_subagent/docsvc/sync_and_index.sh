#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOCS_WORKSPACE="${DOCS_WORKSPACE:-$HOME/.openclaw/workspace-docs}"
DOCS_DIR="${DOCS_ROOT:-$DOCS_WORKSPACE/docs}"
DB="${DOCS_INDEX_DB:-$DOCS_WORKSPACE/docsvc/index.sqlite}"
INDEXER="${DOCS_INDEXER:-$SCRIPT_DIR/index_pdfs.py}"
PYTHON_BIN="${DOCS_INDEX_PYTHON:-$SCRIPT_DIR/.venv/bin/python}"
LOCK_FILE="${DOCS_INDEX_LOCK_FILE:-$DOCS_WORKSPACE/docsvc/.index.lock}"
DOCS_GIT_REMOTE="${DOCS_GIT_REMOTE:-origin}"
DOCS_GIT_BRANCH="${DOCS_GIT_BRANCH:-main}"

if [[ ! -d "$DOCS_DIR" ]]; then
  echo "[docs] missing docs directory: $DOCS_DIR"
  exit 2
fi

if [[ ! -x "$PYTHON_BIN" ]]; then
  PYTHON_BIN="$(command -v python3 || true)"
fi

if [[ -z "${PYTHON_BIN:-}" ]]; then
  echo "[docs] missing python interpreter for indexing"
  exit 2
fi

mkdir -p "$(dirname "$LOCK_FILE")"
exec 9>"$LOCK_FILE"
if ! flock -n 9; then
  echo "[docs] index already running; exiting"
  exit 0
fi

should_index=1

if [[ -d "$DOCS_DIR/.git" ]]; then
  git -C "$DOCS_DIR" fetch "$DOCS_GIT_REMOTE" "$DOCS_GIT_BRANCH"
  local_sha="$(git -C "$DOCS_DIR" rev-parse HEAD)"
  remote_sha="$(git -C "$DOCS_DIR" rev-parse "${DOCS_GIT_REMOTE}/${DOCS_GIT_BRANCH}")"
  if [[ "$local_sha" != "$remote_sha" ]]; then
    git -C "$DOCS_DIR" merge --ff-only "${DOCS_GIT_REMOTE}/${DOCS_GIT_BRANCH}"
    echo "[docs] synced to ${DOCS_GIT_REMOTE}/${DOCS_GIT_BRANCH}"
  else
    echo "[docs] no git changes"
    should_index=0
  fi
fi

if [[ "$should_index" -eq 0 && -f "$DB" ]]; then
  exit 0
fi

DOCS_ROOT="$DOCS_DIR" DOCS_INDEX_DB="$DB" "$PYTHON_BIN" "$INDEXER"

echo "[docs] indexed"
