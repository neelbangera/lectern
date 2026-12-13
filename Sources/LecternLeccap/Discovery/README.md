# Discovery

One discovery pass: Canvas courses that have the recordings tool, then each
followed course's Leccap site page, saved to the app's store. Plan:
[IMPLEMENTATION_PLAN.md](../../../../docs/IMPLEMENTATION_PLAN.md) §4. Facts
behind each request are in [LECCAP_NOTES.md](../../../../docs/LECCAP_NOTES.md)
("Leccap API").

The pass has no UI and no database. The owner's session comes in through
`LeccapSessionFetcher` (`LeccapWebFetcher` in `Session/`), and storage
through `DiscoveryStore`. This target doesn't import `LecternLibrary`, so the
database adapter lives outside it.

| File | Contents |
| --- | --- |
| `LeccapSessionFetcher.swift` | `LeccapSessionFetcher` (one GET: body, final URL, HTTP status, and headers), `FetchedResponse` |
| `DiscoveryStore.swift` | `DiscoveryStore` (read a course and its recordings; upsert a course and recordings) |
| `LeccapDiscoveryError.swift` | `LeccapDiscoveryError`: session expired, request failed, unreadable response, storage failed |
| `LeccapDiscovery.swift` | `LeccapDiscovery.discover()` and the private `Requests` that paces and checks each call |

## Rules

- **One request at a time.** Every request after the first waits through the
  injected `pause`, so tests never wait in real time: `spacing` (2 s) before
  anything that reaches Leccap, Canvas tool pages included, and the shorter
  `canvasSpacing` (0.25 s) before a Canvas API call.
- **Tabs only when needed.** A course already saved had the recordings tool,
  so its `/tabs` request is skipped unless first contact needs the tool page.
- **Backoff.** A 429 or 503 is retried for the same URL, up to
  `backoffRetryLimit` (3) times. Each retry waits through `pause` for the
  `Retry-After` header when present, capped at 8 s (the longest backoff).
  Without the header it waits 2 s, 4 s, then 8 s, in place of `spacing`.
  `Retry-After` is read as delay seconds or an IMF-fixdate HTTP date, measured
  from the pass's `now` (the system clock by default). A date already past
  waits zero, and an unreadable value falls back to the computed wait. After the
  last retry the pass throws `requestFailed`. Session expiry is checked first and
  never retried. Any other status outside 2xx (404 included) throws
  `requestFailed` at once. A fetcher that doesn't set `statusCode` gets the
  default 200, so no backoff runs; one that doesn't set `headers` gets the
  computed wait. `LeccapWebFetcher`, the real session's fetcher, fills
  `headers` from `fetch` results (T-32); a tool launch or page fallback has none.
- **Canvas pages.** The course list is read at `per_page=50` with `page=1, 2, …`
  in order (the `Link` header isn't read, so `rel="next"` isn't used). A batch
  shorter than 50 is the last page. After
  `canvasCoursePageLimit` (10) full pages the pass throws `unexpectedResponse`
  for `course list`, so a server that never sends a short page can't loop.
- **Canvas first.** Each course in the active list that has a term and a
  course code (department and number, such as `TEST 202` from
  `TEST 202 001 FA 2026`) is checked for the "Lecture Recordings" tool. A course
  without the tool is skipped.
- **Only followed courses reach Leccap.** Unfollowed courses with the tool are
  saved with their catalog fields and `isFollowed` false, and get no Leccap
  requests.
- **First contact** for a followed course with no `sitekey`: the tool page (its
  body is the site page), then one product call for the `sitekey`. Later passes
  fetch `/leccap/site/<sitekey>`.
- **Never `statsURL`** (view tracking).
- **Expiry:** each body goes through `isSessionExpired` before it is parsed. On
  expiry the pass throws `sessionExpired` and sends nothing else.
- **Follow flag:** `upsertCourse` writes `isFollowed`, so the pass reads the
  course again right before saving and never reuses an earlier value.
- **Fields the site page lacks** keep their stored values: `duration` (0 for a
  new recording) and the app's own fields. `captionStatus` becomes `ready` when
  the page says captions exist. The pass sets no deck topic: a lecture with no
  title topic is named `Untitled` until a slide deck's topic fills it in
  (`Pipeline/DeckTopics.swift` in the app).
- **New** means an id not saved for that course before the pass. The pass
  returns new recordings in site-page order, junk included, and the caller
  filters on `isJunk`.
- **Errors** never carry a URL or token: request and store causes are dropped,
  and parse failures name only the step (`site page`, `product`).

## Not done yet

- A real later pass, which fetches `/leccap/site/<sitekey>` through the WebView.
  The first-contact pass ran on the real session on 2026-11-02 (EECS 484 and
  491; see the T-17 status in `docs/ORCHESTRATION.md`).
- Recording length. The site page has none, and the product call's length isn't
  read here.

## Tests

[DiscoveryTests.swift](../../../Tests/LecternLeccapTests/DiscoveryTests.swift)
and [DiscoveryFakes.swift](../../../Tests/LecternLeccapTests/DiscoveryFakes.swift):
first contact, naming and sections, a second pass with nothing new, a later
pass with exactly one new recording, sequential paced requests, `statsURL`
never requested, expiry stopping the pass, a follow change during the pass,
kept app fields, and errors that name the step, not a URL. The fake answers a
`page` request from a `path?page=N` key when one is set, and otherwise from the
path key. A fake `scripted` response for a path is used first, one per
request in order, before the pages answer.
[DiscoveryBackoffTests.swift](../../../Tests/LecternLeccapTests/DiscoveryBackoffTests.swift):
429 then success, 503 until the retries run out (pauses of 2, 4, and 8 s),
404 not retried, session expiry not retried at 200, 429, or 503, and
`Retry-After` as seconds (429 and 503), as an HTTP date, missing (the computed
2 s), and over the cap (8 s).
[CanvasPagingTests.swift](../../../Tests/LecternLeccapTests/CanvasPagingTests.swift):
two course-list pages combined, and the page cap ending the pass with
`unexpectedResponse`.
