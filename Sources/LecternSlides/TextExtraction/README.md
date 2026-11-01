# TextExtraction

Turns a slide PDF into Markdown (one `## Slide N` section per page) and
returns the first slide's title line, which deck naming uses. PDFKit only:
no network and no writes.

| File | Holds |
| --- | --- |
| [SlideText.swift](SlideText.swift) | `SlideText` (`markdown`, `title`) and the rules for trimming, blank runs, and empty pages |
| [SlideTextExtractor.swift](SlideTextExtractor.swift) | `SlideTextExtractor.extract(from:)` and `SlideTextError` (`unreadable`, `locked`) |

Tests are in [../../../Tests/LecternSlidesTests](../../../Tests/LecternSlidesTests/), and the PDFs they read are in [../../../Tests/Fixtures/slides](../../../Tests/Fixtures/slides/).
