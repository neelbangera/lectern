# Fixtures

Synthetic test data shared by the test targets. **Everything here is fake:**
course codes (`TEST 101`, `TEST 202`), ids, keys, names (`Exampleson`), and
transcript text. The shapes match the real responses documented in
`docs/LECCAP_NOTES.md`. Never copy real values in; real captures stay in
`media/` (git-ignored).

Tests that read timestamps must use the **`America/Detroit`** time zone.

| File | Shape of | Used for |
| --- | --- | --- |
| `canvas-courses.json` | `GET /api/v1/courses?...&include[]=term`, with the `while(1);` prefix | course list parsing, current-term filter |
| `canvas-tabs-with-recordings.json` | `GET /api/v1/courses/<id>/tabs`, includes "Lecture Recordings" tool 1262 | finding the Leccap tab |
| `canvas-tabs-without-recordings.json` | same, without the tool | courses with no recordings are skipped |
| `site-page-101.html` | Leccap site page with `var recordings = [...]` (escaped `\/` like the real page); `Lecture - 001` / `Discussion - 012` format; junk titles (`DISREGARD`, `Empty Lecture`); untitled lectures; a discussion titled "Lecture recorded on…"; a lecture with captions not ready; a different instructor | recording parsing and naming |
| `site-page-101.expected.json` | expected kind, section, junk, number, topic, instructor, display name, library id per recording | naming rules answer key (M2) |
| `site-page-202.html` | site page in the `TEST 202 011` format (no kind word): one lecture section and four discussion sections, two sharing Fri 12:30 | section rules, discussion prompt |
| `site-page-202.expected.json` | expected naming and sections, `needsSectionChoice: true` | answer key (M2) |
| `product.json` | product API response: panel rectangles, thumbnails `[n, seconds]`, whiteboard images, captions with loops and a misheard term ("MangoDB") | PlaybackInfo parsing, player, cleanup |
| `product-captions-pending.json` | same with `captionStatus: processing`, no captions, no whiteboard | caption polling, no-whiteboard case |
| `okta-redirect.html` | the page a request gets when the session expired | expiry detection |
| `slides/` | tiny generated PDFs (3 decks: text, blank pages, locked); see [slides/README.md](slides/README.md) | slide text extraction (T-12) |
| `vocabulary/` | made-up slide text with `context.py` reference output and exported word frequencies, see its README | vocabulary parity (T-10) |
| `leccap-transcript.md` | made-up Leccap transcript for `TEST 101`, 80 rows: a 6-word loop said 4 times, "Okay." 6 times, a stutter ("I- I think"), misheard terms ("MangoDB", "Mango DB", "Quorbit", "Zan thrux", a misspelled instructor name), and normal repetition that must survive ("We try, we try", "No, no, no, no") | input for the cleanup reference (T-07) |
| `leccap-transcript.cleaned.md` | Python reference output for the transcript above, unedited | cleanup parity (T-07) |
| `leccap-transcript.changes.txt` | Python reference change list for the transcript above, unedited | cleanup parity (T-07) |
| `leccap-context/` | fake course context: `glossary.txt`, `names.txt`, `corrections.tsv` | cleanup parity (T-07) |
| `cleanup/zipf-parity.tsv` | wordfreq's `zipf_frequency` on 477 strings: English words, hyphens, apostrophes, digits, unknown words. Words only, no transcript text | bundled word list parity (T-09) |
| `cleanup/fuzzy-ratio.tsv` | rapidfuzz `fuzz.ratio` on 568 pairs of letter-and-digit strings, including three at exactly 85.0 | fuzzy ratio parity (T-09) |

The two `cleanup/` tables are regenerated, with the bundled word list, by `uv run tools/export-cleanup-tables.py` from the repo root. Don't edit them by hand.

## Cleanup reference (T-07)

The last three rows are the output of `transcription/fix_transcript.py`, run
with the fixture flags from the repo root:

```text
uv run transcription/fix_transcript.py "TEST 101" 1 \
  --input Tests/Fixtures/leccap-transcript.md \
  --context Tests/Fixtures/leccap-context \
  --out Tests/Fixtures/leccap-transcript.cleaned.md \
  --changes Tests/Fixtures/leccap-transcript.changes.txt
```

Regenerate both outputs with that command; don't edit them by hand. The change
list should show the two loops and the misheard terms. The stutter and the
normal repetition should not be in it, and should survive in the cleaned file.
