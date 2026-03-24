---
title: Email BLUF Framework
description: Plain-text BLUF email standard for reliable automated sending
---

# Email BLUF Framework

Use plain text only. No Markdown. No tables. No emojis. No decorative symbols.

## Required Format

Greeting line
(blank line)
BLUF: one sentence with the main point.
(blank line)
Body paragraphs or short dash bullets.
(blank line)
Respectfully,
JARVIS
REPLACE_USER_SHORT_NAME's AI Assistant
REPLACE_PRIMARY_EMAIL

## Rules

1. ASCII only.
2. Use straight quotes only (`'` and `"`).
3. Use normal hyphen bullets (`- `) only when needed.
4. No checkmarks, stars, arrows, smart quotes, or Unicode separators.
5. Keep total length concise and scannable.
6. If data is missing, say so directly; do not invent values.

## Greeting

- Good morning,
- Good afternoon,
- Good evening,

Choose by America/Denver unless recipient timezone is known.

## Intro Logic

- Include "I'm JARVIS, REPLACE_USER_SHORT_NAME's personal AI assistant." only for first-contact external threads.
- Skip intro for recurring self-email automations.

## Sending with gog (preferred)

Use `gog gmail send --body-file -` with a heredoc and return a short status line after sending.
