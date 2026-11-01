# Slide fixtures

Tiny PDFs for `SlideTextExtractor` (task T-12). Everything on them is made up,
and the locked file's password is a made-up test value. The PDFs are written
by [`tools/make-slide-fixtures.swift`](../../../tools/make-slide-fixtures.swift).

| File | Pages | Used for |
| --- | --- | --- |
| `deck-three-slides.pdf` | 3 text pages, a title line on each, an indented line | sections in page order, trimming, title from slide 1 |
| `deck-blank-slides.pdf` | blank, text, blank | blank pages stay as empty sections; no title when slide 1 is blank |
| `deck-locked.pdf` | 1 page, encrypted with a made-up password | `SlideTextError.locked` |

Regenerate with `swift tools/make-slide-fixtures.swift Tests/Fixtures/slides`
from the repository root. This rewrites all three files.
