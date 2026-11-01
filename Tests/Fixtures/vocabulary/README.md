# Vocabulary fixtures

Made-up slide decks for the vocabulary builder (task T-10). The course codes, the names of people (`Mara Exampleson`, `Edgar Codd`), and every line of text are fake.

| Path | Holds |
| --- | --- |
| `test101/slides/*.md` | Slide Markdown in the T-12 shape: one `## Slide N` section per page. The Swift tests read these |
| `test101/slides/*.pdf` | The same text as PDFs, for `transcription/context.py` to read |
| `test101/context/` | Expected output: what `context.py` writes for this course. Byte-for-byte targets, never hand-edited |
| `test202/…` | The same layout for a second course |
| `zipf-en.tsv` | wordfreq's English Zipf value for each word `context.py` looked up on these decks. The Swift tests use it in place of wordfreq |
| `export_python.py` | Regenerates the PDFs, the expected output, and `zipf-en.tsv` |

Regenerate from the repository root with:

```text
uv run Tests/Fixtures/vocabulary/export_python.py
```

The script runs `transcription/context.py` unmodified, with its `SRC` and `OUT` set to this folder, so the output lands in `<course>/context/`. It writes the PDFs first and stops if a PDF does not read back as its Markdown. Versions used for the current files: wordfreq 3.1.1, pymupdf 2.0. A new wordfreq release can change `zipf-en.tsv` and the expected output, so regenerate both together.

The PDFs use the built-in pymupdf font `korea-s`, which reads `•`, `’`, and `–` back unchanged. The Latin base fonts turn `•` into `·`.

`zipf-en.tsv` is test data only. It holds the values for the fixture words, not a word list for the app. A word missing from it fails the Swift test.

Swift check, from the repository root:

```text
swift build && swift test --filter LecternTranscriptsTests
```
