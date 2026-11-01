# Fixtures

Synthetic or scrubbed test data shared by the test targets.

Planned files:

- `canvas-courses.json`, `canvas-tabs.json`: Canvas API responses (fake ids).
- `site-page-484.html`, `site-page-491.html`: Leccap site pages with an
  embedded `var recordings = [...]`, covering both `fileUnder` formats
  (`Lecture - 001` and `EECS 491 011`), junk titles, missing lecture numbers,
  and several discussion sections.
- `product.json`: a product API response with fake keys, a short caption
  list, panel rectangles, thumbnails, and a small whiteboard image list.
- `leccap-transcript.md`: a short made-up transcript with repeated loops and
  misspelled course terms, plus the expected cleaned output.
- `slides/`: tiny generated PDFs for text extraction tests.

Build these from the real captures in `media/har/` by replacing every
identifier and all transcript text. Never copy real values in.
