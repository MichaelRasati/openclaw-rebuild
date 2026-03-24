# Discovery Inventory (Phase 1 Snapshot)

Source of truth was the live local machine state at discovery time.

## Discovered OpenClaw-Relevant Components

- OpenClaw core home: `~/.openclaw`
- Main workspace: `~/.openclaw/workspace`
- Docs workspace: `~/.openclaw/workspace-docs`
- Doc search API service code: `~/.openclaw/workspace-docs/docsvc`
- Local extension bridge: `~/.openclaw/extensions/docsearch`
- User systemd units: `~/.config/systemd/user`

## Relevant Directory Tree (Live)

```text
~/.openclaw/
├── openclaw.json
├── secrets.env
├── extensions/
│   └── docsearch/
│       ├── index.ts
│       └── openclaw.plugin.json
├── workspace/
│   ├── AGENTS.md
│   ├── SOUL.md
│   ├── USER.md
│   ├── MEMORY.md
│   ├── scripts/gaming_leads.py
│   └── .skills/gaming-leads/{SKILL.md,agent.py}
└── workspace-docs/
    ├── AGENTS.md
    ├── docsvc/
    │   ├── docsvc.py
    │   ├── index_pdfs.py
    │   ├── sync_and_index.sh
    │   └── index.sqlite
    └── docs/
        ├── Internal_URLs*
        └── *.pdf
```

## Service Map (Live)

- `openclaw-gateway.service`
  - gateway for Telegram + Discord channel integration
- `openclaw-browser-openclaw.service`
  - headless Chrome CDP profile endpoint
- `docsvc.service`
  - local docs search/page API
- `docs-index.service` + `docs-index.timer`
  - periodic docs sync/reindex
- `docs-sync-index.service` + `docs-sync-index.timer` (legacy duplicate timer set)
  - same script target as `docs-index*`

## Live Units and Start Paths

- gateway:
  - exec: OpenClaw gateway (`node .../openclaw/dist/index.js gateway --port 18789` in live unit)
  - env file: `%h/.openclaw/secrets.env` in drop-in
- browser:
  - exec: `google-chrome-stable ... --remote-debugging-port=18800 ...`
- docsvc:
  - workdir: `%h/.openclaw/workspace-docs/docsvc`
  - exec: `%h/.openclaw/workspace-docs/docsvc/.venv/bin/uvicorn docsvc:app ... --port 7777`
- indexing:
  - exec: `%h/.openclaw/workspace-docs/docsvc/sync_and_index.sh`

## Secrets/Env Variable Names Observed (Names Only)

- `TELEGRAM_BOT_TOKEN`
- `DISCORD_BOT_TOKEN`
- `OPENROUTER_API_KEY`
- `OPENCLAW_GATEWAY_TOKEN`
- `OPENAI_API_KEY` (supported in rebuilt template)
- `GOOGLE_CLIENT_SECRET`
- `GOG_KEYRING_PASSWORD`
- `YOUTUBE_API_KEY`

## Dependency Inventory Observed

- OpenClaw CLI `2026.3.2`
- Node `v22.x`
- Python `3.12.x`
- docsvc deps: `fastapi`, `uvicorn`, `PyMuPDF`
- main script deps: `google-api-python-client`, `openai`, `python-dotenv`

## Runtime Assumptions

- user-level systemd available and running
- loopback ports:
  - `18789` gateway
  - `18800` browser CDP
  - `7777` docsvc
- OpenClaw config and secrets under `~/.openclaw`
- extension path under `~/.openclaw/extensions/docsearch`

## Filesystem Assumptions

- docs source under `~/.openclaw/workspace-docs/docs`
- doc index db under `~/.openclaw/workspace-docs/docsvc/index.sqlite`
- main agent data/log writes under workspace subdirectories

## Model/Provider Assumptions

- OpenRouter configured as primary provider path
- OpenAI-Codex auth profile present in config metadata
- per-agent model routing via OpenClaw agent defaults/list entries

## Security Features Already Present in Live Setup

- `~/.openclaw` directory mode `700`
- secrets/config files mode `600`
- service hardening drop-ins (`UMask`, `NoNewPrivileges`, `PrivateTmp`)
- docsvc stricter hardening (`ProtectSystem`, `ProtectHome`, `ReadWritePaths`)
- loopback-bound local APIs

## Fragile/Machine-Specific Points Found

- duplicate docs timers executing same script (`docs-index` and `docs-sync-index`)
- hardcoded token in live gateway base unit `Environment=` line (overridden but still risky)
- absolute home paths embedded in live unit files
- docs sync branch handling previously errored in timer runs

## Unanswered Questions That Matter

- whether docs repo should always be git-backed or sometimes manual file drop only
- preferred Codex auth mode on fresh machine (key vs oauth profile flow)
