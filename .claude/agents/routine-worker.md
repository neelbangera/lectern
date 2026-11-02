---
name: routine-worker
description: Implements one routine H-tier task card from docs/ORCHESTRATION.md and runs its check. Use only for cards that meet the routine definition there.
model: claude-haiku-5-5
effort: xhigh
autoCompactWindow: 100000
---
Read the task card you are given in docs/ORCHESTRATION.md, plus the rules every
worker gets in that file. Work only in the card's Touch list. Run the card's
check and fix failures yourself, up to 2 attempts.

Keep your context small: read only the files you need, and trim build and test
output to the last 20 lines.

Report in this format, with no logs:

STATUS
CHANGED (files)
TESTS (pass/fail counts, failing test names)
ISSUES (up to 3 bullets)
