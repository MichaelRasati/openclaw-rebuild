# Architecture Reconstruction

## Live Design Reconstructed

The working deployment is a shared OpenClaw gateway with channel binding split:
- Telegram channel -> `main` agent workspace (`~/.openclaw/workspace`)
- Discord channel -> `docs` subagent workspace (`~/.openclaw/workspace-docs`)

Discord docs retrieval is provided by a local FastAPI service (`docsvc`) backed by SQLite FTS indexing.

## Components

1. `openclaw-gateway.service`
- Single OpenClaw gateway process.
- Loads `~/.openclaw/openclaw.json`.
- Uses `~/.openclaw/secrets.env` for bot/provider tokens.
- Hosts channel integrations and agent routing.

2. `openclaw-browser-openclaw.service`
- Headless Chrome CDP endpoint for OpenClaw browser profile.
- Loopback only.

3. `docsvc.service`
- FastAPI (`docsvc.py`) on loopback (`127.0.0.1:${DOCSVC_PORT}`).
- Exposes:
  - `/health`
  - `/files`
  - `/search`
  - `/page`

4. `docs-index.service` + `docs-index.timer`
- Runs `sync_and_index.sh`.
- Syncs docs git repo (if configured), then indexes `.pdf/.md/.txt`.
- Uses lock file to prevent overlapping runs.

## Discord PDF/Doc Q&A Pipeline

1. Ingest
- `index_pdfs.py` scans docs root recursively.
- Accepts `.pdf`, `.md`, `.txt`.

2. Parse
- PDF page text extracted with PyMuPDF (`fitz`).
- Text normalized (whitespace compaction).

3. Index
- SQLite database with:
  - `docs_meta` (path, mtime)
  - `docs_fts` (FTS5 content rows by page)
  - `docs_urls` (path -> URL mapping)
- Deletes stale rows when source files are removed.

4. Retrieve
- `docsvc.py` builds FTS query from user tokens (prefix stemming + OR fallback).
- Optional `path` scoping.
- snippet-based result payload includes page number and metadata.

5. Grounding/Citations
- `Internal_URLs*` mapping hot-loaded to attach `display_name` + `internal_url`.
- Folder URLs are filtered out as non-document URLs.
- Plugin formatter strips `.pdf` from displayed labels.

6. Plugin bridge
- `extensions/docsearch/index.ts` registers OpenClaw tool:
  - `op=files`
  - `op=search`
  - `op=page`
- Calls local docsvc endpoints.

## Component Communication

- Telegram/Discord events enter `openclaw-gateway.service`.
- Binding rules route Telegram traffic to `main`, Discord traffic to `docs`.
- `docs` agent calls `docsearch` plugin.
- `docsearch` plugin calls `docsvc` HTTP endpoints on loopback.
- `docsvc` reads from SQLite index and returns grounded snippets/pages.

## Logging and Error Handling

- Primary runtime logs are in user journal:
  - `openclaw-gateway.service`
  - `docsvc.service`
  - `docs-index.service`
- `sync_and_index.sh` exits non-zero on hard failures and uses lock file to avoid overlap.
- validation scripts surface unit status and recent logs when checks fail.
- `/gaming-leads` writes dedicated file logs in workspace (`logs/gaming_leads.log`).

## Telegram Main/Admin Agent

- Main workspace seeds from `telegram_main_agent/workspace_seed`.
- Custom `/gaming-leads` command implemented by:
  - `scripts/gaming_leads.py`
  - skill wrapper `.skills/gaming-leads/agent.py`
- Script uses YouTube Data API + model scoring + SQLite storage in workspace data directory.

## Provider/Model Design

Shared `secrets.env` pattern:
- OpenRouter: `OPENROUTER_API_KEY`
- OpenAI key path: `OPENAI_API_KEY`
- OpenAI-Codex OAuth profile entry supported in config

Agent model defaults are configured via `.env`:
- `MAIN_AGENT_MODEL`
- `DOCS_AGENT_MODEL`
- `HEARTBEAT_MODEL`

## Reliability + Security

- systemd user services with restart policies.
- hardening drop-ins:
  - `UMask=0077`
  - `NoNewPrivileges=true`
  - `PrivateTmp=true`
  - docsvc: `ProtectSystem=strict`, `ProtectHome=read-only`, `ReadWritePaths=...`
- secrets/config mode checks in validation scripts.
- duplicate legacy docs timer (`docs-sync-index.timer`) intentionally disabled in bootstrap/repair to avoid race/failure loops.
