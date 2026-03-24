# Gap Analysis

## Fully Reconstructed

- Telegram main/admin channel binding and service path (through gateway)
- Discord docs subagent binding and restricted tool profile
- docsvc API/indexing pipeline (parse, index, retrieve, page fetch)
- docsearch plugin integration path
- systemd user service model (gateway, browser, docsvc, docs-index timer)
- shared `.env` + `secrets.env` pattern
- bootstrap/validate/repair/restart/uninstall script set

## Improvements Applied vs Live

- removed hardcoded secret from service template path
- parameterized ports/timer cadence/paths via `.env`
- replaced duplicate docs timers with single managed `docs-index.timer`
- added lock-based and explicit fetch/merge behavior in sync/index script
- sanitized copied workspace seed data and URL examples
- added explicit validation checks and repair flow scripts

## Approximations

- codex auth mode represented as supported config profile; exact interactive oauth flow remains manual
- cron job payloads from live setup are documented as optional and not auto-imported

## Manual Pieces Not Inferable/Automatable

- new Telegram bot token creation
- new Discord app/bot creation and intents setup
- allowlist ID selection
- docs repository credentials/access for private git remotes
- any custom personal workflow text the user wants in workspace seed files
