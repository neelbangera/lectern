# LecternTranscriptsTests

Unit tests for `LecternTranscripts`. See [../README.md](../README.md) for what each test target covers and the rule against real data in fixtures.

| File | Covers |
| --- | --- |
| `RepeatFilterTests.swift` | repeat filter on inline synthetic text: thresholds, phrase lengths, punctuation, loops across segments, guards |
| `RepeatFilterFixtureTests.swift` | T-07 fixture: loop removals match the Python change list, and the dropped rows |
| `LecternTranscriptsTests.swift` | placeholder build check |
