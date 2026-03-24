# systemd User Services

Units are installed to:
- `~/.config/systemd/user/`

## Core Units

1. `openclaw-gateway.service`
- OpenClaw gateway process.
- Handles Telegram and Discord channels and agent routing.
- Reads `~/.openclaw/.env` and `~/.openclaw/secrets.env`.

2. `openclaw-browser-openclaw.service`
- Headless Chrome CDP endpoint for OpenClaw browser profile.

3. `docsvc.service`
- FastAPI service for document search/page retrieval.
- Loopback bind only.

4. `docs-index.service` (oneshot)
- Runs docs sync + index script.

5. `docs-index.timer`
- Triggers periodic index runs (default every 30 min).

## Hardening

- gateway/docsvc drop-ins include:
  - `UMask=0077`
  - `NoNewPrivileges=true`
  - `PrivateTmp=true`
- docsvc adds:
  - `ProtectSystem=strict`
  - `ProtectHome=read-only`
  - `ReadWritePaths` limited to docsvc path

## Commands

Reload unit files:
```bash
systemctl --user daemon-reload
```

Status:
```bash
systemctl --user status openclaw-gateway.service
systemctl --user status docsvc.service
systemctl --user status docs-index.timer
```

Logs:
```bash
journalctl --user -u openclaw-gateway.service -n 100 --no-pager
journalctl --user -u docsvc.service -n 100 --no-pager
journalctl --user -u docs-index.service -n 100 --no-pager
```

## Reliability Notes

- Rebuild scripts disable `docs-sync-index.timer` if found, preventing duplicate index jobs.
- `sync_and_index.sh` uses a file lock to prevent overlapping runs.
