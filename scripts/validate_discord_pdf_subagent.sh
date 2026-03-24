#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../shared/lib.sh"
load_project_env

failures=0

check_file() {
  local path="$1"
  if [[ -f "$path" ]]; then
    info "OK file: $path"
  else
    warn "Missing file: $path"
    failures=$((failures + 1))
  fi
}

check_file "$DOCSVC_DIR/docsvc.py"
check_file "$DOCSVC_DIR/index_pdfs.py"
check_file "$DOCSVC_DIR/sync_and_index.sh"
check_file "$DOCSVC_DIR/.venv/bin/python"
check_file "$OPENCLAW_HOME/extensions/docsearch/index.ts"
check_file "$OPENCLAW_HOME/extensions/docsearch/openclaw.plugin.json"
check_file "$DOCS_INDEX_DB"

if [[ -f "$OPENCLAW_CONFIG_PATH" ]]; then
  if jq -e '.bindings[] | select(.match.channel=="discord" and .agentId=="docs")' "$OPENCLAW_CONFIG_PATH" >/dev/null; then
    info "Config binding discord -> docs present"
  else
    warn "Config binding discord -> docs missing"
    failures=$((failures + 1))
  fi

  if jq -e '.plugins.entries.docsearch.enabled == true' "$OPENCLAW_CONFIG_PATH" >/dev/null; then
    info "docsearch plugin enabled in config"
  else
    warn "docsearch plugin not enabled in config"
    failures=$((failures + 1))
  fi
fi

for unit in docsvc.service; do
  if systemd_unit_is_enabled "$unit"; then
    info "Unit enabled: $unit"
  else
    warn "Unit not enabled: $unit"
    failures=$((failures + 1))
  fi

  if systemd_unit_is_active "$unit"; then
    info "Unit active: $unit"
  else
    warn "Unit not active: $unit"
    print_recent_logs "$unit" 40
    failures=$((failures + 1))
  fi
done

if systemd_unit_is_enabled docs-index.timer; then
  info "Unit enabled: docs-index.timer"
else
  warn "Unit not enabled: docs-index.timer"
  failures=$((failures + 1))
fi

if systemd_unit_is_active docs-index.timer; then
  info "Unit active: docs-index.timer"
else
  warn "Unit not active: docs-index.timer"
  failures=$((failures + 1))
fi

if systemctl --user list-unit-files | grep -q '^docs-sync-index\.timer'; then
  if systemd_unit_is_enabled docs-sync-index.timer; then
    warn "Legacy timer docs-sync-index.timer is still enabled; disable to avoid duplicate indexing runs"
    failures=$((failures + 1))
  else
    info "Legacy timer docs-sync-index.timer is disabled"
  fi
fi

if command -v curl >/dev/null 2>&1; then
  if curl -fsS "http://127.0.0.1:${DOCSVC_PORT}/health" >/tmp/openclaw-docsvc-health.json 2>/dev/null; then
    info "docsvc health endpoint reachable"
  else
    warn "docsvc health endpoint unreachable at :${DOCSVC_PORT}"
    failures=$((failures + 1))
  fi
  rm -f /tmp/openclaw-docsvc-health.json
fi

if command -v sqlite3 >/dev/null 2>&1 && [[ -f "$DOCS_INDEX_DB" ]]; then
  docs_count="$(sqlite3 "$DOCS_INDEX_DB" 'select count(*) from docs_meta;' 2>/dev/null || echo "0")"
  fts_count="$(sqlite3 "$DOCS_INDEX_DB" 'select count(*) from docs_fts;' 2>/dev/null || echo "0")"
  if [[ "$docs_count" == "0" || "$fts_count" == "0" ]]; then
    warn "Doc index appears empty (docs_meta=$docs_count docs_fts=$fts_count)"
    failures=$((failures + 1))
  else
    info "Doc index populated (docs_meta=$docs_count docs_fts=$fts_count)"
  fi
fi

if [[ "$failures" -gt 0 ]]; then
  die "Discord PDF subagent validation failed ($failures issue(s))"
fi

info "Discord PDF subagent validation passed"
