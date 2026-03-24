# Fresh Machine Install

## 1. Prerequisites

Install required packages first (example for Debian/Ubuntu):

```bash
sudo apt update
sudo apt install -y \
  bash curl git jq sqlite3 python3 python3-venv python3-pip \
  nodejs npm gettext-base
```

Install Google Chrome Stable if you want browser profile parity (`openclaw-browser-openclaw.service`).

## 2. Prepare Project

```bash
cp .env.example .env
cp secrets.env.example secrets.env
chmod 600 secrets.env
```

Edit `.env` and `secrets.env` with your values.

Alternative (recommended): use interactive installer
```bash
./installer.sh
```
This can populate `.env`, optionally set secrets, install a managed OpenClaw block in `~/.bashrc`, run bootstrap, and run validation.

## 3. Required Manual Inputs

- `TELEGRAM_BOT_TOKEN`
- `DISCORD_BOT_TOKEN`
- `OPENCLAW_GATEWAY_TOKEN`
- `OPENROUTER_API_KEY` and/or `OPENAI_API_KEY`
- allowlist IDs:
  - `TELEGRAM_ALLOW_FROM_JSON`
  - `DISCORD_ALLOW_FROM_JSON`
- docs repo details (if auto-sync desired):
  - `DOCS_REPO_URL`
  - `DOCS_REPO_BRANCH`

## 4. Bootstrap

```bash
./bootstrap_all.sh
```

This performs:
- dependency checks
- workspace/docsvc/plugin install
- OpenClaw config render (`~/.openclaw/openclaw.json`)
- systemd user unit install/reload
- service enable/start
- initial docs indexing

## 5. Validate

```bash
./validate_all.sh
```

## 6. Runtime Ops

- restart Telegram main path:
```bash
./scripts/restart_telegram_main_agent.sh
```
- restart Discord docs path:
```bash
./scripts/restart_discord_pdf_subagent.sh
```
- force docs reindex now:
```bash
./scripts/reindex_discord_pdf_docs.sh
```
- repair all:
```bash
./repair_all.sh
```

## 7. Optional Uninstall

```bash
./uninstall_all.sh
```

This keeps your secrets/config/workspaces by default.  
Use purge flags only when intentional:

```bash
./uninstall_all.sh --purge-workspaces --purge-extensions
```
