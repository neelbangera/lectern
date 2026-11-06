# Session

The owner's UMich session and the hidden browser that uses it. Facts behind
each choice are in [LECCAP_NOTES.md](../../../docs/LECCAP_NOTES.md) ("Sign-in
and Cloudflare").

| File | Contents |
| --- | --- |
| `UMichWebSession.swift` | `UMichWebSession`: the persistent data store, sign-in, sign-out, restoring and saving cookies; `UMichSignInError` |
| `SignInWindow.swift` | The visible window: opens Canvas, finishes when `/api/v1/users/self` answers 200 |
| `LeccapWebFetcher.swift` | `LeccapWebFetcher`, the real `LeccapSessionFetcher`, and its pure rules |
| `SessionCookieVault.swift` | `SessionCookieVault`: session-only cookies in a private file |

This is the one place outside `LecternApp` that draws a window, because the
sign-in view shares the fetcher's data store.

## Rules

- **Cookies in a private file.** Canvas and Okta hold the login in session-only
  cookies, which WebKit drops on quit, so the persistent data store alone
  doesn't survive a relaunch. They are copied to
  `~/Library/Application Support/Lectern/credentials/umich-session.plist` (folder 0700, file
  0600) a second after
  they change and restored before the first request. Sign-out deletes them.
  The password never passes through Lectern.
- **Signed-in flag.** `isSignedIn` needs the saved flag and saved cookies. It
  doesn't check the server, so a session that ends later still reads as signed
  in; the fetcher reports that as expiry.
- **Normal requests** run `fetch` from a page on the URL's origin. That page is
  an empty simulated one, so no extra request is sent.
- **Failed `fetch`.** A redirect to Okta fails in `fetch`, because Okta sends no
  CORS headers. The URL is then opened as a page, which lets Okta redirect back
  if its own session is alive, and `fetch` is tried once more. A page that stops
  at sign-in is returned with its final URL, so `isSessionExpired` sees it.
- **Headers** come with the `fetch` result, so a `Retry-After` reaches Discovery.
  Browsers hide `Set-Cookie` from scripts, so no cookie comes through.
- **Tool pages** (`/courses/<id>/external_tools/<id>`) are opened with
  `display=borderless`, so the LTI launch fills the window. The body is the HTML
  of the Leccap page it ends on.
- **Canvas API 401** throws `LeccapDiscoveryError.sessionExpired`, because
  Canvas answers a signed-out API call with 401 and no Okta redirect.
- **One request at a time,** queued inside the fetcher, since one web view can't
  serve two.
- **Never log** cookies, headers, URLs, or bodies.

## Not done yet

- The fallback after a failed `fetch` hasn't run against a real expired Leccap
  session.
- Only a `fetch` result has headers. A tool launch and the Okta fallback page
  return none, so a throttled launch waits the computed backoff.
- A tool launch that ends on a Canvas sign-in page reports `unexpectedResponse`,
  not expiry. In a pass, the Canvas API's 401 comes first.
- How long a session lasts on the server is unknown.

## Tests

`Tests/LecternLeccapTests/WebFetcherRulesTests.swift` covers the pure rules and
cookie encoding. The web views need the real app; run a debug build
with `LECTERN_DEV_SESSION_CHECK=1` (see `Sources/LecternApp/README.md`).
