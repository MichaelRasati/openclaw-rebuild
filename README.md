# OpenClaw Rebuild Project

Repo-ready rebuild of a working local OpenClaw deployment using `systemctl --user`, split into:
- Telegram main/admin agent
- Discord PDF/document Q&A subagent
- shared config, secrets, services, validation, and repair tooling

This project was reverse-engineered from a live machine and sanitized for safe sharing.

## Quick Start

1. Run the interactive installer (recommended):
```bash
./installer.sh
```

2. Or manual mode:
copy templates:
```bash
cp .env.example .env
cp secrets.env.example secrets.env
```
fill placeholders in `.env` and `secrets.env` (do not commit secrets), then run:
```bash
./bootstrap_all.sh
```
3. Validate:
```bash
./validate_all.sh
```

## Project Layout

```text
.
├── bootstrap_all.sh
├── validate_all.sh
├── repair_all.sh
├── uninstall_all.sh
├── shared/
├── scripts/
├── systemd/
├── telegram_main_agent/
├── discord_pdf_subagent/
└── docs/
```

## Core Behavior Preserved

- `openclaw-gateway.service` runs Telegram + Discord channel handling.
- `openclaw-browser-openclaw.service` provides headless Chrome CDP for OpenClaw browser profile.
- `docsvc.service` serves local search APIs for indexed docs.
- `docs-index.timer` periodically syncs/reindexes docs.
- shared `secrets.env` supports OpenRouter and OpenAI/OpenAI-Codex profile setup.

## Safety Notes

- No live secret values are included.
- Templates use placeholder values only.
- Service/file permissions are hardened (`700`/`600` where appropriate).
- Validation scripts check for missing secrets, weak file modes, and service failures.

## Read Next

- `INSTALL.md`
- `ARCHITECTURE.md`
- `MIGRATION_CHECKLIST.md`
- `docs/DISCOVERY_INVENTORY.md`
- `docs/GAP_ANALYSIS.md`
- `docs/SECRETS.md`
- `docs/TROUBLESHOOTING.md`
