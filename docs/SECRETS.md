# Secrets and Env Variables

Use two files:
- `.env` (non-secret runtime settings)
- `secrets.env` (secret values, mode `600`)

## Required `secrets.env` Variables

- `OPENCLAW_GATEWAY_TOKEN`
- `TELEGRAM_BOT_TOKEN`
- `DISCORD_BOT_TOKEN`
- `OPENROUTER_API_KEY` (required if using OpenRouter models)

## Optional `secrets.env` Variables

- `OPENAI_API_KEY` (for OpenAI key-based model/provider use)
- `YOUTUBE_API_KEY` (required for `/gaming-leads`)
- `GOOGLE_CLIENT_SECRET` (optional integration)
- `GOG_KEYRING_PASSWORD` (optional integration)

## Required `.env` Variables

- `TELEGRAM_ALLOW_FROM_JSON`
- `DISCORD_ALLOW_FROM_JSON`
- `MAIN_AGENT_MODEL`
- `DOCS_AGENT_MODEL`
- `HEARTBEAT_MODEL`

## Optional `.env` Variables

- `OPENCLAW_HOME`
- `OPENCLAW_CONFIG_PATH`
- `OPENCLAW_GATEWAY_PORT`
- `OPENCLAW_BROWSER_PORT`
- `DOCSVC_PORT`
- `DOCS_REPO_URL`
- `DOCS_REPO_BRANCH`
- `DOCS_GIT_REMOTE`
- `DOCS_INDEX_INTERVAL_MINUTES`

## Provider Switching

OpenRouter example:
- `MAIN_AGENT_MODEL="openrouter/stepfun/step-3.5-flash:free"`
- `DOCS_AGENT_MODEL="openrouter/stepfun/step-3.5-flash:free"`
- `OPENROUTER_API_KEY` must be set.

Codex/OpenAI example:
- `MAIN_AGENT_MODEL="openai-codex/gpt-5.3-codex"`
- `DOCS_AGENT_MODEL="openai-codex/gpt-5.3-codex"`
- authenticate OpenAI-Codex profile via OpenClaw auth flow; or use key-based OpenAI model with `OPENAI_API_KEY`.

## Secret Safety Rules

- Never commit `secrets.env`.
- Keep `chmod 600 secrets.env`.
- Keep `~/.openclaw` as `chmod 700`.
- Do not place secrets in systemd unit `Environment=` lines.
