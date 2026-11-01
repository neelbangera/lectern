# LecternTranscriptsTests

Unit tests for `LecternTranscripts`. See [../README.md](../README.md) for what each test target covers and the rule against real data in fixtures.

| File | Covers |
| --- | --- |
| `RepeatFilterTests.swift` | repeat filter on inline synthetic text: thresholds, phrase lengths, punctuation, loops across segments, guards |
| `RepeatFilterFixtureTests.swift` | T-07 fixture: loop removals match the Python change list, and the dropped rows |
| `LecternTranscriptsTests.swift` | placeholder build check |
| [AudioFetcherTests.swift](AudioFetcherTests.swift) | ffmpeg argument arrays, reconnect flags for URLs, missing ffmpeg, failed and timed-out steps, the URL kept out of errors, tool lookup. Fake runner only |
| [ParakeetTranscriberTests.swift](ParakeetTranscriberTests.swift) | uv arguments, made-up helper JSON parsed to `.parakeet` segments, missing uv, failures, bad or missing output. Fake runner only |
| [SubprocessRunnerTests.swift](SubprocessRunnerTests.swift) | the real runner on `/bin/ls` (exit status and stderr) and `/bin/sleep` (time limit); no ffmpeg or Parakeet |
| [AudioManualRunTests.swift](AudioManualRunTests.swift) | manual run on one local lecture; skipped unless `LECTERN_MANUAL_AUDIO` and `LECTERN_MANUAL_WORK` are set. Prints timing and counts only |
| [AudioTestSupport.swift](AudioTestSupport.swift) | `ScriptedRunner` (fake `ProcessRunning` actor) and temp folder helpers |
| [VocabularyBuilderTests.swift](VocabularyBuilderTests.swift) | Parity with `transcription/context.py` on the made-up decks in [../Fixtures/vocabulary](../Fixtures/vocabulary/README.md), byte for byte; `corrections.tsv` is left alone; course codes and lecture prefixes |
