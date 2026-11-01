# Vocabulary

Swift port of `transcription/context.py`. Ranks distinctive terms, acronyms, code-like words, phrases, and names from slide Markdown (T-12 output, one `## Slide N` section per page) into a course's glossary, per-lecture lists, and `names.txt`. It does no network calls and reads no PDFs. `Vocabulary.write(to:)` is the only code that writes files, and it never overwrites `corrections.tsv`.

| File | Holds |
| --- | --- |
| [VocabularyBuilder.swift](VocabularyBuilder.swift) | `VocabularyBuilder` (`build(decks:courseCode:)`, `courseCode(forSlug:)`) and the steps that rank terms, names, and lecture numbers |
| [Vocabulary.swift](Vocabulary.swift) | `SlideDeck`, `Vocabulary` (`glossary`, `lectures`, `names`), and `write(to:)` |
| [TermRules.swift](TermRules.swift) | Token, acronym, code, phrase, and name rules; the word-frequency lookup is injected here |
| [SurfaceForms.swift](SurfaceForms.swift) | How the slides spell each term, so the chosen display form matches context.py |

The frequency lookup is `zipfFrequency: (String) -> Double`, which must return the same values as wordfreq's `zipf_frequency(word, "en")`. The app gets it from `WordFrequency.englishZipf()`. The tests fill it from `Tests/Fixtures/vocabulary/zipf-en.tsv`.

Tests are in [../../../Tests/LecternTranscriptsTests/VocabularyBuilderTests.swift](../../../Tests/LecternTranscriptsTests/VocabularyBuilderTests.swift), and the decks and expected output are in [../../../Tests/Fixtures/vocabulary](../../../Tests/Fixtures/vocabulary/README.md).
