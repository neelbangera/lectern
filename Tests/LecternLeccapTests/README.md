# LecternLeccapTests

Unit tests for `LecternLeccap`. See [../README.md](../README.md) for what each test target covers and the rule against real data in fixtures.

| File | Covers |
| --- | --- |
| `CanvasParsingTests.swift` | course list (code, id, trimmed term, `while(1);` prefix, sign-in page rejected), "Lecture Recordings" tab found or absent |
| `SitePageParsingTests.swift` | site page title and recordings from `site-page-101.html` and `site-page-202.html`, `\/` escapes, brackets in titles, Detroit-time start, missing list throws |
| `ProductParsingTests.swift` | MP4 URL, frame size, layout rectangles (only with `_present` 1), slide times, whiteboard from the writing-surface source, `showWhiteboard` from `info` (false when missing), captions in order, pending captions, missing media throws |
| `SessionParsingTests.swift` | expiry from the Okta fixture and an Okta host; normal Leccap page and a mention of Okta in text are not expired |
| `BrowserCookiesTests.swift` | Chromium cookie decryption (with and without the host hash), only sign-in hosts read, Chromium times, Brave then the default browser first, Firefox `mozLz40` decoding, cookie flags |
| `DiscoveryTests.swift` | a discovery pass over fakes: first contact and sitekey, naming and sections, a second pass with nothing new, a later pass with exactly one new recording, sequential paced requests (full spacing before Leccap, short before the Canvas API), saved courses skipping their tabs request, `statsURL` never requested, expiry stops the pass, a follow change during the pass, kept app fields, errors name the step not a URL |
| `CanvasPagingTests.swift` | course list read over two pages (page 1 full, page 2 short) and combined; the page cap ends the pass with `unexpectedResponse` after exactly the cap's number of course-list requests |
| `DiscoveryBackoffTests.swift` | 429 then success; 503 until the retry limit (pauses 2, 4, 8 s, then `requestFailed`); 404 not retried; session expiry not retried at 200, 429, or 503; `Retry-After` as seconds, as an HTTP date, missing, and over the cap; a `Retry-After` header decoded from a `fetch` result |
| `WebFetcherRulesTests.swift` | the session fetcher's pure rules: `fetch` results and their headers, tool page detection and full-window launch, Canvas 401, origins, cookie encoding |
| `SessionCookieVaultTests.swift` | the cookie file in a temporary folder: save, load, delete, and owner-only permissions (file 0600, folder 0700) |
| `DiscoveryFakes.swift` | fake session (fixture pages by path, or by `path?page=N` when a `page` query is sent; `scripted` responses per path used first, one per request; logs requests and pauses, tracks overlap), fake store with upsert rules, failing session, course-row and pass helpers |
| `FixtureHelpers.swift` | reads files from `Tests/Fixtures/` relative to this file (`#filePath`) |

Every raw input fixture is covered: the Canvas JSON files, both site pages,
both product responses, and the Okta page. The `*.expected.json` files are
answer keys for the naming rules and are not read here.

Test data is made up (`example.invalid` URLs, `FAKE-` ids, `Example` titles). Timestamp tests use the `America/Detroit` time zone.
