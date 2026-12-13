# LecternLeccap

Talks to UMich systems: the signed-in session, Canvas, and Leccap. Facts
behind every call are in `docs/LECCAP_NOTES.md` ("Leccap API"). Plan:
IMPLEMENTATION_PLAN.md §4. Pure parsers for Canvas and Leccap responses are
in `Parsing/`; the session is in `Session/`.

## Owns

- **Session:** a persistent `WKWebsiteDataStore` shared by the visible
  sign-in view (Canvas login, Okta and Duo) and a hidden worker `WKWebView`,
  with session-only cookies kept in a private file. See `Session/README.md`.
- **Request path:** Leccap calls run inside the hidden WebView via
  `callAsyncJavaScript` + `fetch`, because Leccap sits behind Cloudflare.
  `URLSession` with copied cookies also passed on 2026-11-02, but isn't used.
- **Canvas client:** active courses with terms; course tabs; find the
  "Lecture Recordings" tool (id `1262`, also matched by label). Strips the
  `while(1);` prefix.
- **First contact per course:** open the Canvas tool page so Canvas signs the
  LTI launch, read the `recordings` list, and learn the course `sitekey`.
- **Discovery:** fetch `/leccap/site/<sitekey>` and parse the embedded
  `var recordings = [...]` JSON.
- **Product API:** `/leccap/player/api/product/?rk=<rk>` → `PlaybackInfo`
  (MP4 URL from `mediaPrefix` + `sitekey` + `movie_exported_name`, panel
  rectangles, thumbnails `[n, seconds]`, whiteboard `aux_sources` and
  `info.showWhiteboard`, captions).
- **Politeness:** one request at a time, small delays (2 s before anything
  that reaches Leccap, 0.25 s before a Canvas API call), backoff. Discovery reads
  `Retry-After` from the real fetcher's headers (T-32).

## Never

- Store the UMich password, or log cookies, tokens, URLs, or transcript text.
- Call the player's view-tracking `statsURL`.
- Crawl courses the owner doesn't follow.

## Tests

`Tests/LecternLeccapTests`: parsing of synthetic site pages, product API
responses, and Canvas JSON from `Tests/Fixtures/`, plus the session's pure rules.
