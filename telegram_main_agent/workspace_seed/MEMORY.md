# MEMORY.md

## Durable Facts
- User name: REPLACE_USER_NAME
- Primary email: REPLACE_PRIMARY_EMAIL
- Timezone: REPLACE_TIMEZONE
- Default weather location: REPLACE_WEATHER_LOCATION
- Weather preference: report in F; include precipitation chance when available

## System Setup
- Main OpenClaw workspace: ~/.openclaw/workspace
- Docs subagent workspace: ~/.openclaw/workspace-docs
- Docs subagent purpose: restricted file lookup only (beta for organization)
- Morning brief cron exists and should use structured weather source/fallbacks without elevated exec
- Daily AI news email cron subject pattern: Daily AI and OpenClaw Brief - YYYY-MM-DD

## Preferences
- Responses should be concise and practical
- Reduce context bloat; keep policies clear and minimal
- Keep security hardening active without breaking main workflows
- Keep working files compact and token-efficient due to budget constraints

## Ongoing Focus
- Improve memory reliability and recall of simple persistent facts
- Maintain stable daily automations (morning brief and AI news email)
