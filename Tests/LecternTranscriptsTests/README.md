# LecternTranscriptsTests

Unit tests for `LecternTranscripts`. See [../README.md](../README.md) for what each test target covers and the rule against real data in fixtures.

| File | Covers |
| --- | --- |
| [VocabularyBuilderTests.swift](VocabularyBuilderTests.swift) | Parity with `transcription/context.py` on the made-up decks in [../Fixtures/vocabulary](../Fixtures/vocabulary/README.md), byte for byte; `corrections.tsv` is left alone; course codes and lecture prefixes |
