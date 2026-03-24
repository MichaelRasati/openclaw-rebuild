# Telegram Main/Admin Agent

## Purpose

Primary OpenClaw admin agent for Telegram, including custom command workflows (notably `/gaming-leads`).

## Runtime Pieces

- main workspace: `~/.openclaw/workspace`
- custom script: `~/.openclaw/workspace/scripts/gaming_leads.py`
- skill wrapper: `~/.openclaw/workspace/.skills/gaming-leads/agent.py`
- dedicated python venv: `~/.openclaw/workspace/.venv-gaming-leads`

## Behavior

- Telegram channel is bound to agent `main` in `openclaw.json`.
- Native and custom command flows are enabled.
- Elevated tool execution allowlist is restricted by Telegram user IDs in `TELEGRAM_ALLOW_FROM_JSON`.
- Provider/model selection is centralized in `.env` (`MAIN_AGENT_MODEL`, `HEARTBEAT_MODEL`) and rendered into `openclaw.json`.

## `/gaming-leads` Pipeline

- discovers candidate YouTube gaming channels
- filters channels by subscriber/view/recentness criteria
- scores leads using model provider credentials
- writes SQLite DB + CSV report + logs in workspace data/log directories

## Operations

Bootstrap:
```bash
./scripts/bootstrap_telegram_main_agent.sh
```

Validate:
```bash
./scripts/validate_telegram_main_agent.sh
```

Repair:
```bash
./scripts/repair_telegram_main_agent.sh
```

Restart:
```bash
./scripts/restart_telegram_main_agent.sh
```

## Failure Modes to Watch

- missing `TELEGRAM_BOT_TOKEN`
- allowlist mismatch (correct ID not present)
- OpenClaw CLI not installed in PATH
- `YOUTUBE_API_KEY` missing for `/gaming-leads`
- browser service not running when browser-bound features are used
