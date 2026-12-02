# Tests

Unit tests, one folder per target, run with `swift test`. Written with
**Swift Testing** (`import Testing`); XCTest isn't available with Command
Line Tools. See IMPLEMENTATION_PLAN.md §12.

| Folder | Covers |
| --- | --- |
| [LecternCoreTests](LecternCoreTests/) | Naming, sections, junk, numbering, slide deck mapping |
| [LecternLeccapTests](LecternLeccapTests/) | Parsing Canvas, site page, and product API responses; discovery paging, backoff, and `Retry-After` |
| [LecternTranscriptsTests](LecternTranscriptsTests/) | Repeat filter, vocabulary check, corrections, parity with the Python scripts |
| [LecternSlidesTests](LecternSlidesTests/) | Drive listing diff, slide text extraction, naming |
| [LecternLibraryTests](LecternLibraryTests/) | Front matter, indexes, file layout, publish decisions, migration mapping |
| [LecternWorkerTests](LecternWorkerTests/) | Job queue and scheduler |
| [LecternQuizTests](LecternQuizTests/) | Claude Code runner, question normalization, writer and grader prompts, quiz store; a live CLI test behind `LECTERN_LIVE_CLAUDE=1` |
| [LecternAppTests](LecternAppTests/) | App models and pipeline job bodies, banners, renames, the player's content and layout memory (`LecternPlayer` has no test target of its own) |
| [Fixtures](Fixtures/) | Shared synthetic test data |

The SwiftUI views in `LecternPlayer` and `LecternApp` are checked by hand with
the milestone checklists (playing a real lecture can't be a unit test).

**No real data in fixtures:** no site keys, recording keys, URLs, emails,
cookies, or real transcripts. Real captures live in `media/` (git-ignored)
for manual checks only.
