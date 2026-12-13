# LecternQuiz

The lecture quiz's engine: writes free-response questions for a recording,
grades answers, and stores quizzes and outcomes. It calls Claude through the
owner's installed Claude Code CLI (`claude -p`), which uses their Claude
login, not an API key. This is the only target allowed to call Claude.
Shared types (`LectureQuiz`, `QuizCheckpoint`, `QuizWriting`, `QuizGrading`,
…) are in `LecternCore/Models/Quiz.swift`. Depends only on `LecternCore`.

## Files

| File | Contents |
| --- | --- |
| `ClaudeModel.swift` | `ClaudeModel` (haiku, sonnet, opus, fable) with CLI alias, Settings name, and defaults (grading sonnet, writing opus); `ClaudeEffort` (low, medium, high, xhigh, max; defaults grading low, writing high); `ClaudeChoice`, a model and effort together |
| `ClaudeError.swift` | `ClaudeError`: not installed, not signed in, failed with exit code, timed out, unreadable reply. Fixed text that never repeats the prompt |
| `ClaudeRunner.swift` | `ClaudeCall`, the `ClaudeRunning` protocol, `ClaudeCodeRunner` (finds the binary, builds arguments, runs `Process` with the prompt on stdin, reads both pipes at once, kills the child on timeout or cancellation), `ClaudeReply` (reads the JSON envelope) |
| `QuizNormalizer.swift` | `CheckpointDraft`, `QuizNormalizer` (sort, clamp, snap to slide change or segment end, drop empty and crowded stops, ids, `coversFrom`), `LectureQuiz.fingerprint(of:)` |
| `ClaudeQuizWriter.swift` | `ClaudeQuizWriter: QuizWriting`: prompt, rules, and schema for writing checkpoints; a discussion gets extra rules for one deeper stop per worked problem, about every 8 to 12 min (the effort it's given, high by default; 10 min timeout) |
| `ClaudeQuizGrader.swift` | `ClaudeQuizGrader: QuizGrading`: prompt, rules, and schema for grading with hints that never give the answer (the effort it's given, low by default; 90 s timeout) |
| `QuizStore.swift` | `QuizStore` actor: `<recordingID>.json` per quiz, `outcomes.jsonl`, and which checkpoints are finished |

## How Claude Code is run

```
claude -p --model <alias> --effort <level> --tools "" --no-session-persistence
  --setting-sources "" --strict-mcp-config --output-format json
  --system-prompt <rules> --json-schema <schema>
```

- The prompt goes on stdin. The working directory is an empty folder in
  `~/Library/Caches/Lectern/claude-cwd`, so no project `CLAUDE.md` is read.
  The environment is inherited.
- The binary is found at `LECTERN_CLAUDE_PATH`, then `/opt/homebrew/bin`,
  `/usr/local/bin`, `~/.local/bin`, and `~/.claude/local`. PATH isn't used.
- The reply's `structured_output` is preferred; the JSON in `result` is the
  fallback.
- On timeout or cancellation the child gets SIGTERM, then SIGKILL after 3 s,
  and the call waits for it to exit.
