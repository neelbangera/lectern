# LecternSlidesTests

Unit tests for `LecternSlides`. See [../README.md](../README.md) for what each test target covers and the rule against real data in fixtures.

| File | Covers |
| --- | --- |
| `SlideTextExtractionTests.swift` | Markdown sections, trimming, blank pages, and title rules on inline text; extraction, blank-page, locked, and missing-file cases on the PDFs in [../Fixtures/slides](../Fixtures/slides/) |
| `SlideSyncTests.swift` | Slide sync with the fakes: new, unchanged, changed, and renamed files; renames remove the old copies only after a save, keep them on a failed download or save, and leave a similarly named deck alone; retries after failures; missing and failed LibreOffice; unreadable and locked PDFs; unsupported and removed files; unmapped decks; duplicate stems; listing errors without URLs or tokens; other folders untouched; record JSON round trip |
| `DeckFileNameTests.swift` | Name-to-lecture mapping table (T-06 examples, spaced names, ambiguous and untitled cases), the `Lec 06` join, and file kinds by MIME type |
| `GoogleAuthorizerTests.swift` | PKCE (RFC 7636 example), client ID shape, sign-in URL, redirect checks, token exchange, refresh, shared refresh, `invalid_grant`, sign-out, error codes |
| `GoogleDriveClientTests.swift` | Folder queries and escaping, paging, metadata, download and Slides export, failed downloads, the 401 retry, error text |
| `GoogleTokenFileTests.swift` | The token file in a temporary folder: save, load, delete, and 0600 permissions |
| `GoogleFakes.swift` | Fake token store, sign-in page, and transport |
| `SlideSyncFakes.swift` | Fake `DriveClient` (an actor), `SlideDeckStore` (an actor, with a switch that makes saves fail), and `PresentationConverter`, plus the fixture, temporary-folder, and Detroit-date helpers. No network, Google, or LibreOffice |
