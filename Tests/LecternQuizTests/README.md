# LecternQuizTests

Tests for `LecternQuiz`. Fakes stand in for Claude; process tests run small
shell scripts in a temporary folder through `LECTERN_CLAUDE_PATH`.

- `ClaudeCodeRunnerTests`: arguments, binary lookup order and the override, a fake `claude` that gets a 2 MB prompt on stdin, sign-in and exit-code failures, timeout and cancellation killing the child (including one that ignores SIGTERM), reply parsing, error text, and `ClaudeModel`.
- `QuizNormalizerTests`: sorting, snapping, clamping, dropping empty and crowded stops, ids and `coversFrom`, and the transcript fingerprint.
- `ClaudeQuizWriterTests`: the writer's prompt (slide times, one-decimal seconds, capped slide text), rules, schema, and the call it makes; the grader's prompt with earlier tries, rules, and reply checks.
- `QuizStoreTests`: quiz round trip, the outcome log, and the finished-checkpoint rules.
- `LiveClaudeTests`: runs the real CLI with a made-up six-minute lecture. Skipped unless `LECTERN_LIVE_CLAUDE=1`.
- `QuizTestData.swift`: `FakeRunner`, a temporary folder helper, fake script writer, and made-up transcripts.
