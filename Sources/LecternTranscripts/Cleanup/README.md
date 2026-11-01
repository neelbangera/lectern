# Cleanup

Swift port of the cleanup in `transcription/fix_transcript.py`: the repeat filter, then corrections and the vocabulary check. `CleanupContext` reads the context folder; the rest is pure code. Nothing here writes files or calls a network service.

| File | Holds |
| --- | --- |
| [RepeatFilter.swift](RepeatFilter.swift) | `RepeatFilter.apply(to:)`: cuts looping phrases to one copy, across segments |
| [TranscriptCleanup.swift](TranscriptCleanup.swift) | `TranscriptCleanup.clean(_:context:)`, which runs the filter and then the check row by row, and `CleanedTranscript` (segments, change list, `markdown`) |
| [CleanupContext.swift](CleanupContext.swift) | `CleanupContext(folder:lecture:zipfFrequency:)`: reads `glossary.txt`, `names.txt` (first 80 lines), `lectures/NNN.txt`, and `corrections.tsv` the way `load_terms` does |
| [VocabularyCheck.swift](VocabularyCheck.swift) | `correct`, `acceptable`, and the word scan: the span search and its guards, in the same order as the Python |
| [FuzzyMatch.swift](FuzzyMatch.swift) | `FuzzyMatch.ratio` (rapidfuzz's `fuzz.ratio`) and `bestMatch` (`process.extractOne` with a cutoff, first choice wins ties) |

The word frequencies come from `WordFrequency.englishZipf()` in [../Resources](../Resources/README.md). Pass the loader's result as `zipfFrequency`.

## Order and output

The change list is the repeat cuts first, then each row's corrections and term swaps in row order. That is the order `fix_transcript.py` writes. Timestamps are rebuilt from each segment's start as `mm:ss` or `h:mm:ss`. Python keeps the row's original text, so a stamp written another way (such as `0:05`) comes out as `00:05`.

## Known differences from the Python

- Replacements in corrections.tsv are literal. Python's `re.sub` also reads backslash escapes in the replacement text.
- The lowercasing is Swift's, not Python's `casefold()`, apart from `ß`. Letters outside ASCII can casefold differently in rare cases.

## Tests

`Tests/LecternTranscriptsTests`: `CleanupFixtureTests` (T-07 fixture, byte for byte), `VocabularyCheckTests` (guard cases recorded from `correct()`), `FuzzyMatchTests` (rapidfuzz table), and `WordFrequencyTests` (wordfreq parity table, and the vocabulary fixtures through the bundled list).
