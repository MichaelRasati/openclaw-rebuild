# Gaming Leads Skill

Discovers gaming YouTube channels and scores them for short-form repurposing leads.

## Usage

In chat: `/gaming-leads run`
or: `/gaming-leads status <channelId> [set <field> <value>]`
or: `/gaming-leads cleanup`

Requires `YOUTUBE_API_KEY` in workspace `secrets.env`.

## Output

- `run`: Returns JSON summary with inserted count, scored count, and report path
- `status`: Shows lead details or updates a field
- `cleanup`: Deletes stale leads (new > 30 days)

## Storage

Database: `data/gaming_leads/gaming_leads.db`
Reports: `data/gaming_leads/report_YYYY-MM-DD.csv`
Logs: `logs/gaming_leads.log`

## Notes

Uses the LLM configured in `openclaw.json` (OpenRouter or OpenAI). No extra setup.
