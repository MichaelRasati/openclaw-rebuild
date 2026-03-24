# Migration Checklist

## Feature Parity Checklist

- [ ] OpenClaw gateway service installed and running
- [ ] Telegram channel enabled and bound to `main` agent
- [ ] Discord channel enabled and bound to `docs` agent
- [ ] docsearch extension installed in `~/.openclaw/extensions/docsearch`
- [ ] docsvc API running on loopback
- [ ] docs indexing timer enabled (`docs-index.timer`)
- [ ] duplicate legacy timer disabled (`docs-sync-index.timer`)
- [ ] docs index DB present and non-empty (`docs_meta`, `docs_fts`)
- [ ] Telegram custom command `/gaming-leads` available
- [ ] shared secrets file loaded by gateway and services

## Fresh-Machine Deployment Checklist

- [ ] Installed dependencies (`jq`, `sqlite3`, `python3-venv`, `node`, `npm`, `envsubst`)
- [ ] Created `.env` from `.env.example`
- [ ] Created `secrets.env` from `secrets.env.example`
- [ ] Added real API keys/tokens
- [ ] Added Telegram and Discord allowlist IDs
- [ ] Created/added docs source files under `~/.openclaw/workspace-docs/docs`
- [ ] Ran `./bootstrap_all.sh`
- [ ] Ran `./validate_all.sh`

## Security Checklist

- [ ] `~/.openclaw` mode is `700`
- [ ] `~/.openclaw/secrets.env` mode is `600`
- [ ] no real secrets committed to git
- [ ] service logs checked for accidental secret echoes
- [ ] auth tokens not hardcoded in systemd unit body

## Troubleshooting Checklist

- [ ] `systemctl --user status openclaw-gateway.service`
- [ ] `systemctl --user status docsvc.service`
- [ ] `systemctl --user status docs-index.timer`
- [ ] `journalctl --user -u openclaw-gateway.service -n 100`
- [ ] `journalctl --user -u docsvc.service -n 100`
- [ ] `curl -fsS http://127.0.0.1:7777/health`
- [ ] `./scripts/reindex_discord_pdf_docs.sh`
- [ ] `./repair_all.sh`

## Machine-Specific Paths Parameterized

- `OPENCLAW_HOME`
- `OPENCLAW_CONFIG_PATH`
- `OPENCLAW_SECRETS_FILE`
- `OPENCLAW_GATEWAY_PORT`
- `OPENCLAW_BROWSER_PORT`
- `DOCSVC_PORT`
- `DOCS_ROOT`
- `DOCS_INDEX_DB`

## Manual Inputs Still Required

- API keys and bot tokens
- Telegram/Discord IDs for allowlists
- new Discord bot/app creation + intents
- optional OpenAI-Codex OAuth auth flow
- docs repo URL/branch details (or manual docs file population)
