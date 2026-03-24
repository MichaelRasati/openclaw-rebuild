# Troubleshooting

## 1) Service Not Starting

Check status:
```bash
systemctl --user status openclaw-gateway.service
systemctl --user status docsvc.service
systemctl --user status docs-index.timer
```

Check logs:
```bash
journalctl --user -u openclaw-gateway.service -n 120 --no-pager
journalctl --user -u docsvc.service -n 120 --no-pager
journalctl --user -u docs-index.service -n 120 --no-pager
```

## 2) Missing/Misconfigured Secrets

Run:
```bash
./validate_all.sh
```

Fix:
- confirm required keys in `secrets.env`
- ensure mode is `600`
- rerun:
```bash
./repair_all.sh
```

## 3) Discord Doc Answers Missing or Weak

Check docsvc health:
```bash
curl -fsS http://127.0.0.1:7777/health
```

Reindex:
```bash
./scripts/reindex_discord_pdf_docs.sh
```

Verify DB contents:
```bash
sqlite3 ~/.openclaw/workspace-docs/docsvc/index.sqlite 'select count(*) from docs_meta;'
sqlite3 ~/.openclaw/workspace-docs/docsvc/index.sqlite 'select count(*) from docs_fts;'
```

## 4) Timer Sync Failures

Known issue in live setup was duplicate timers running same script.

Confirm only one timer enabled:
```bash
systemctl --user is-enabled docs-index.timer
systemctl --user is-enabled docs-sync-index.timer
```

Expected:
- `docs-index.timer` enabled
- `docs-sync-index.timer` disabled

## 5) Telegram Bot Not Responding

- confirm `TELEGRAM_BOT_TOKEN` and allowlist user IDs
- restart services:
```bash
./scripts/restart_telegram_main_agent.sh
```
- verify gateway logs for auth or channel errors

## 6) Full Recovery

```bash
./repair_all.sh
./validate_all.sh
```
