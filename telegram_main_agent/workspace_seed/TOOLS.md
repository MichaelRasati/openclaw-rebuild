# TOOLS.md - Local Notes

Skills define _how_ tools work. This file is for _your_ specifics — the stuff that's unique to your setup.

## What Goes Here

Things like

- Camera names and locations
- SSH hosts and aliases
- Preferred voices for TTS
- Speakerroom names
- Device nicknames
- Anything environment-specific

## Examples

```markdown
### Cameras

- living-room → Main area, 180° wide angle
- front-door → Entrance, motion-triggered

### SSH

- home-server → 192.168.1.100, user admin

### TTS

- Preferred voice Nova (warm, slightly British)
- Default speaker Kitchen HomePod
```

## Why Separate

Skills are shared. Your setup is yours. Keeping them apart means you can update skills without losing your notes, and share skills without leaking your infrastructure.

---

Add whatever helps you do your job. This is your cheat sheet.

## Model Budget Policy

- Default model for routine tasks: **or/stepfun/step-3.5-flash:free**
- Use stronger model (Codex) only for:
  - complex reasoning/planning
  - multi-step coding tasks that need deep context
  - strategy synthesis
  - PR reviews
- Simple operations (file writes, reads, data transforms, CSV updates) should use the free model.
- Git/GitHub ops (push/pull, PR ops) should use free model unless solving complex merge/review problems.

## Dashboard Access

- Replace with environment-specific dashboard/tunnel details if used.
