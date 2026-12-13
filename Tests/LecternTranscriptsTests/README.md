# LecternTranscriptsTests

Unit tests for `LecternTranscripts`. See [../README.md](../README.md) for what each test target covers and the rule against real data in fixtures.

| File | Covers |
| --- | --- |
| `RepeatFilterTests.swift` | repeat filter on inline synthetic text: thresholds, phrase lengths, punctuation, loops across segments, guards |
| `RepeatFilterFixtureTests.swift` | T-07 fixture: loop removals match the Python change list, and the dropped rows. Its `fixture` and `segments(fromRows:)` helpers are shared with the cleanup tests |
| [CleanupFixtureTests.swift](CleanupFixtureTests.swift) | T-07 fixture, full cleanup: the Markdown and the change list match the Python files byte for byte; stutters and normal repetition survive |
| [VocabularyCheckTests.swift](VocabularyCheckTests.swift) | Vocabulary check guards on one row each (merges, real-word swaps, everyday and function-word spans, punctuation, substrings, corrections.tsv, names); expected text and changes recorded from `fix_transcript.py`'s `correct()` |
| [FuzzyMatchTests.swift](FuzzyMatchTests.swift) | Fuzzy ratio against rapidfuzz on the 568 pairs in `Fixtures/cleanup/fuzzy-ratio.tsv`; the cutoff at exactly 85; ties go to the first choice |
| [WordFrequencyTests.swift](WordFrequencyTests.swift) | Bundled word list against wordfreq on `Fixtures/cleanup/zipf-parity.tsv`; known values; the vocabulary fixtures run through the bundled list. Also `cleanupFixtureRows`, which reads those tables |
| `LecternTranscriptsTests.swift` | placeholder build check |
| [AudioFetcherTests.swift](AudioFetcherTests.swift) | ffmpeg argument arrays, reconnect flags for URLs, a URL downloaded first and read locally, the fallback to the URL for an unreadable layout, a failed download, missing ffmpeg, failed and timed-out steps, the URL kept out of errors, tool lookup. Fake runner and downloader only |
| [MP4AudioIndexTests.swift](MP4AudioIndexTests.swift) | built `moov` boxes: audio chunks from the sound track only, `co64`, fragmented or audio-less files, tables that don't add up, joining and splitting ranges, large and to-the-end box sizes |
| [ParakeetTranscriberTests.swift](ParakeetTranscriberTests.swift) | uv arguments, made-up helper JSON parsed to `.parakeet` segments, missing uv, failures, bad or missing output. Fake runner only |
| [SubprocessRunnerTests.swift](SubprocessRunnerTests.swift) | the real runner on `/bin/ls` (exit status and stderr) and `/bin/sleep` (time limit); no ffmpeg or Parakeet |
| [AudioManualRunTests.swift](AudioManualRunTests.swift) | manual run on one local lecture; skipped unless `LECTERN_MANUAL_AUDIO` and `LECTERN_MANUAL_WORK` are set. Manual network audio fetch; skipped unless `LECTERN_MANUAL_AUDIO_URL` is set. Prints timing and counts only |
| [AudioTestSupport.swift](AudioTestSupport.swift) | `ScriptedRunner` (fake `ProcessRunning` actor) and temp folder helpers |
| [VocabularyBuilderTests.swift](VocabularyBuilderTests.swift) | Parity with `transcription/context.py` on the made-up decks in [../Fixtures/vocabulary](../Fixtures/vocabulary/README.md), byte for byte; `corrections.tsv` is left alone; course codes and lecture prefixes |
