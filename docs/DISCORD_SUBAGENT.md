# Discord PDF/Document Subagent

## Purpose

Answer Discord DM policy/document questions from locally indexed docs, with citations.

## Runtime Pieces

- OpenClaw docs agent workspace: `~/.openclaw/workspace-docs`
- docsvc API: `~/.openclaw/workspace-docs/docsvc/docsvc.py`
- indexer: `~/.openclaw/workspace-docs/docsvc/index_pdfs.py`
- sync/index runner: `~/.openclaw/workspace-docs/docsvc/sync_and_index.sh`
- plugin bridge: `~/.openclaw/extensions/docsearch/index.ts`

## Ingestion and Indexing

- Supported files: `.pdf`, `.md`, `.txt`
- Parser:
  - PyMuPDF for PDFs
  - plain-text read for markdown/text
- Chunking strategy:
  - PDF: one chunk per page (`page` column in FTS rows)
  - `.md`/`.txt`: single chunk (`page=1`)
- Metadata extraction:
  - `path`, `page`, `mtime` (for change detection)
  - `display_name` + `internal_url` from `Internal_URLs*`
- DB: SQLite FTS5 (`index.sqlite`)
  - `docs_meta`: file mtimes
  - `docs_fts`: searchable content
  - `docs_urls`: path->URL mappings
- URL mapping source:
  - `Internal_URLs*` in docs root (json/json5/csv/txt variants accepted)

## Retrieval Behavior

- `docsearch op=files`:
  - filename/path candidate discovery
  - catalog behavior for generic “what files are available” queries
- `docsearch op=search`:
  - FTS query + snippets
  - optional file-path narrowing
- Ranking/reranking:
  - primary ranking is SQLite FTS match order
  - lightweight fallback query logic is used when first query returns no hits
  - no separate embedding reranker in current live-equivalent design
- `docsearch op=page`:
  - reads one PDF page

## Citation Grounding

- Returns display name + page + internal URL when present.
- Folder URLs are filtered as non-document links.
- display names strip `.pdf` suffix in plugin output.

## Operations

Bootstrap:
```bash
./scripts/bootstrap_discord_pdf_subagent.sh
```

Validate:
```bash
./scripts/validate_discord_pdf_subagent.sh
```

Repair:
```bash
./scripts/repair_discord_pdf_subagent.sh
```

Reindex:
```bash
./scripts/reindex_discord_pdf_docs.sh
```

Update/rebuild flow:
1. sync docs git repo (optional if `DOCS_REPO_URL` configured)
2. run indexer
3. restart docsvc (script default)
4. gateway continues using plugin against refreshed local API

Restart:
```bash
./scripts/restart_discord_pdf_subagent.sh
```

## Failure Modes to Watch

- docs sync git errors (branch mismatch or auth failure)
- empty/old index DB
- duplicate timers causing overlapping sync/index runs
- missing `Internal_URLs` map (still works, but without hyperlinks)
- missing Discord bot token or allowlist IDs
- very large PDFs increase indexing time; timer interval should leave room for completion

## Access Scope

- Discord channel policy is configured in OpenClaw config as DM + allowlist.
- `DISCORD_ALLOW_FROM_JSON` controls who can invoke the docs agent.
- docs agent tool profile is intentionally restricted (no shell/fs/web command groups).
