# LecternLeccapTests

Unit tests for `LecternLeccap`. See [../README.md](../README.md) for what each test target covers and the rule against real data in fixtures.

| File | Covers |
| --- | --- |
| `CanvasParsingTests.swift` | course list (code, id, trimmed term, `while(1);` prefix, sign-in page rejected), "Lecture Recordings" tab found or absent |
| `SitePageParsingTests.swift` | site page title and recordings from `site-page-101.html` and `site-page-202.html`, `\/` escapes, brackets in titles, Detroit-time start, missing list throws |
| `ProductParsingTests.swift` | MP4 URL, frame size, layout rectangles (only with `_present` 1), slide times, whiteboard from the writing-surface source, captions in order, pending captions, missing media throws |
| `SessionParsingTests.swift` | expiry from the Okta fixture and an Okta host; normal Leccap page and a mention of Okta in text are not expired |
| `FixtureHelpers.swift` | reads files from `Tests/Fixtures/` relative to this file (`#filePath`) |

Every raw input fixture is covered: the Canvas JSON files, both site pages,
both product responses, and the Okta page. The `*.expected.json` files are
answer keys for the naming rules and are not read here.

Test data is made up (`example.invalid` URLs, `FAKE-` ids, `Example` titles). Timestamp tests use the `America/Detroit` time zone.
