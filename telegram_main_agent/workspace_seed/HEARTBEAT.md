# Heartbeat (MANDATORY APPEND)

Every heartbeat MUST append to `heartbeats.json` before output.

1. Determine today’s file: `memory/YYYY-MM-DD.json` (America/Denver). Load it. Extract `sections.work` → `work` (empty if missing).
2. Read `heartbeats.json`, get last entry (if exists).
3. Build entry:
   - `ts`: current time `MM/DD-HH:MM`
   - `work`: Only the 2-3 most recent items, max 2 sentences total
4. Append entry to `heartbeats.json`.
5. Output:
   📅 <ts>
   🛠️ Work: <concise summary, 2 sentences max>

Notes:
- Keep `heartbeats.json` entries minimal; extra historical fields allowed.
- Scheduling (interval, active hours) is configured in `openclaw.json`.
- No context/token/model lines.
- Be extremely concise. Focus only on what was just completed or is in progress.