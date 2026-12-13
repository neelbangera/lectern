# Leccap media notes

Observed on 2026-10-31 from EECS 484 Fall 2026, lecture "01 Intro, Almomani"
(saved pages, the media file, and live browser research with the Chrome
DevTools MCP), plus EECS 491's recording list. **The "Leccap API" section below
is the authoritative source;** older estimates further down are kept only
where the API agrees.

## Leccap API (found 2026-10-31)

### Sign-in and Cloudflare

- Leccap sign-in is **UMich Okta** (OpenID Connect). Unauthenticated API calls
  get `302` to `okta.umich.edu/oauth2/default/v1/authorize?...`, redirecting
  back to `leccap.engin.umich.edu/auth/redirect_uri`.
- The session is a `PHPSESSID` cookie on `leccap.engin.umich.edu` (plus
  analytics cookies). Launching Leccap from Canvas also sets it.
- `leccap.engin.umich.edu` sits behind **Cloudflare**, and pages load a
  Cloudflare challenge script (`/cdn-cgi/challenge-platform/...`). Requests
  from a real browser engine (a `WKWebView`) are safest; plain `URLSession`
  calls need the WebView's cookies.
- **`URLSession` with copied cookies passes Cloudflare** (tested 2026-11-02,
  twice): `/leccap/site/<sitekey>` returned 200 with no `cf-mitigated` header and
  a full recording list. This is one request from this Mac, not proof under
  load, so Lectern keeps using the WebView.
- **The login is in session-only cookies** (found 2026-11-02). After a sign-in,
  only Okta's device and username cookies and analytics cookies had reached disk;
  no Canvas session or Okta session cookie. A persistent `WKWebsiteDataStore`
  therefore loses the login on quit. Lectern copies those cookies to a private file.
- **Brave keeps Okta's session on disk** (checked 2026-11-06). Its cookie
  database held `okta.umich.edu` `idx` and `JSESSIONID` and Shibboleth's
  `__Host-shib_idp_session`, all session cookies, with no "continue where you
  left off" setting found. No Canvas cookie was there; Canvas signs in through
  Okta. Lectern borrows these to skip its sign-in window
  (`BrowserCookies.swift`). On 2026-11-08 the borrowed cookies reached Okta's
  password page, so Brave's Okta session had ended on the server even though
  the cookies were still on disk.
- **Canvas's `/login` stops at a landing page** (checked 2026-11-08): signed
  out, `/` goes to `/login`, which goes to `canvas.it.umich.edu` and waits for a
  click. `/login/saml` goes straight to Shibboleth and Okta, so the sign-in
  window and renewal start there.
- **Canvas answers a signed-out API call with `401`,** with no Okta redirect, so
  `isSessionExpired` alone doesn't catch it. The Okta body and host checks did
  not match any real signed-in response.
- **`?display=borderless` on the tool page** makes the LTI launch fill the
  window. The hidden WebView then ends on `leccap.engin.umich.edu` with the
  site page, and the same-origin product call works straight after.
- S3 media (MP4, slide thumbnails, whiteboard images) needs **no** sign-in.

### Canvas: course list and the Leccap link

- `GET https://umich.instructure.com/api/v1/courses?enrollment_state=active&include[]=term`
  works with the Canvas session cookie (responses start with `while(1);`,
  which must be stripped before parsing JSON). Returns id, `course_code`
  (`EECS 484 FA 2026`), and term name (`Fall 2026`).
- `GET /api/v1/courses/<id>/tabs` lists course navigation. Leccap is the
  external tool **"Lecture Recordings", tool id `1262`**
  (`/courses/<id>/external_tools/1262`). Courses without recordings (for
  example GERMAN 364) don't have it.
- That tab makes Canvas POST a signed LTI 1.1 form to
  `https://leccap.engin.umich.edu/leccap_api/lti`. Lectern can't sign it
  itself, so it opens the Canvas tab in a WebView, which also signs it in to
  Leccap. The LTI response is the course's site page (below).
- Neither EECS course has a Canvas Files tab, so slides are not on Canvas.

### Course recording list

- The LTI response and `GET /leccap/site/<sitekey>` (with a session) both
  embed the full list as JSON in the page:

  ```js
  var recordings = [{"id":535071,"title":"01 Intro, Almomani",
    "date":"9/1/2026 • 4:29 PM","timestamp":1788294541,
    "fileUnder":"Lecture - 001","description":"","captions":true,
    "url":"/leccap/player/r/<rk>","topics":[]}, ...];
  var liveRecordings = [];
  ```

  `timestamp` is the Unix start time. `url` holds the recording key `rk`.
- **`fileUnder` formats differ by course.** EECS 484 uses `Lecture - 001` /
  `Discussion - 012`. EECS 491 uses `EECS 491 001` (lecture) and
  `EECS 491 011`…`016` (discussions) with no kind word, so the kind must come
  from the section number (UMich: 001–009 lectures, 010+ discussions) when
  the word is missing. The site title lists the sections:
  `EECS 491 001 / 002 / 011 / … / 016 - Fall 2026`.
- Titles are unreliable: EECS 491's are all `Lecture recorded on <date>`,
  even for discussions. EECS 484 has junk entries (`DISREGARD -- Empty
  discussion`, `Empty Lecture`, `Empty Discussion`). The `Empty Lecture` on
  10/22 is probably why transcript 013 is missing.
- Learn the `sitekey` once from Canvas (via the product API's `sitekey`
  field), then fetch the site page directly.

### Recording details: the product API

`GET /leccap/player/api/product/?rk=<rk>` (needs a session) returns JSON with
everything the player needs:

- `sitekey`, `sitename`, `recordingkey`, `title`, `date`, `published`,
  `mediaPrefix` (`//s3.amazonaws.com/leccap.engin.umich.edu/media/`).
- `info.products[0]`:
  - `movie_exported_name` (`<recordingId>`), `movie_type` (`mp4`),
    duration, file size, bitrates, `viewer_name`
    (`Video and Slides (720p max)`). MP4 URL =
    `https:` + `mediaPrefix` + `sitekey` + `/` + `movie_exported_name` + `.mp4`.
  - **Exact layout:** `movie_exported_video_{left,top,width,height}` =
    0, 0, 640, 480 and `movie_exported_slides_{left,top,width,height}` =
    640, 0, 1280, 800 (the 4:3 slides are letterboxed inside that area),
    plus `_present` flags. Use these, never hard-coded rectangles.
  - `slides_folder`, `has_aux_sources`, `movie_audio_channel_count`.
  - **The `movie_exported_*` numbers arrive as strings** (`"1920"`, `"1"`), not
    JSON numbers (found 2026-11-02). Fixtures use numbers, so
    `parseProduct` accepts both.
- `info.thumbnails`: slide-change list of `[n, seconds]`, for example
  `[1213, 4978]`, so thumbnail `t1213.jpg` is at 4978 s. Folder:
  `mediaPrefix + sitekey + "/" + thumbnails_folder + "/t<n>.jpg"` (160x120).
- `info.aux_sources`: extra views that are **not in the MP4**:
  - `kind: writing-surface`, `name: Whiteboard`: an **image sequence**,
    `images: [["a1-0.jpg", 0], ["a1-1.jpg", 5], ...]` (file, seconds),
    about one every 3 s (1,659 images for 83 min), 3166x847 JPEGs, in the
    same folder. In this room it is a wide shot of the projection screens,
    with the instructor's pen annotations. Also `thumbnails` at 448x120.
  - `kind: display-screen`, `name: Second Projector`: empty here.
  - `info.showWhiteboard`: whether the player shows it by default. Lectern reads
    it as `PlaybackInfo.showWhiteboard` and hides the whiteboard when it's false
    (T-30). A saved layout overrides it.
- `info.captions`: Leccap's transcript, `[{text, intime, outtime}]` in
  seconds (1,473 entries), plus `captionStatus` (`ready`). No need to scrape
  the transcript panel. **Text holds literal `<br />` tags** (681 of the 1,473
  captions; found 2026-11-02) and no other markup; `parseProduct` turns them
  into spaces. Cues are in order and don't overlap.
- `info.words` (empty here) and `words_reviewed`.
- `statsURL` (`/leccap_api/view/update/<sitekey>/<id>`) is the player's
  view-tracking endpoint. Lectern should not call it.



## Video file

- The player loads one plain MP4 from S3. It is not a stream (no HLS or DASH):

  ```text
  https://s3.amazonaws.com/leccap.engin.umich.edu/media/<siteId>/<recordingId>.mp4
  ```

  `<siteId>` is the course site ID from `/leccap/site/<siteId>`. The observed
  `<recordingId>` looks like `1788294541-303-O-c7-13`.
- The first part of the recording ID is the recording start time as a Unix
  timestamp. `1788294541` is 2026-09-01 16:29:01 EDT, which matches the
  overview card's `9/1/2026 • 4:29 PM`.
- The file was readable without signing in (`HTTP 200`, no signed query
  string) and supports range requests (`Accept-Ranges: bytes`). UMich could
  change this at any time, so ingest must also work from the signed-in browser.
- Streams: H.264 1920x800 at 30 fps, and AAC 44.1 kHz stereo.
- Fast start: the `moov` index comes right after `ftyp` at the start of the
  file, so players can start and seek over HTTP without downloading it all.
  `AVPlayer` can play the S3 URL directly (confirmed 2026-11-02). It
  buffers far ahead of playback; see `docs/PLAYER_NOTES.md`.
- Size: 862,830,153 bytes for 4979.7 s (83 min), about 10 MB per minute.
- Audio only (`ffmpeg -vn -c:a copy`): 48 MB.
- Audio over the network (checked 2026-11-21, an 817 MB, 78-minute
  recording): `ffmpeg -vn` on the URL reads the whole file on one connection,
  about 0.35 MB/s, so about 40 minutes. The audio is about 6% of the file, in
  9,421 chunks of about 5 KB interleaved with video, and the `moov` (2.8 MB)
  lists them. Fetching just those chunks as range requests took 108 s on 8
  connections, 59 s on 16, and 39 s on 32; each request is latency-bound.

## One file, all views

The MP4 is a fixed composite of every view. The player's Video, Slides, and
Whiteboard sizes are applied in the browser by cropping regions onto canvases,
so user settings never change the stored file. The layout was identical at
10:00 and 60:00.

Superseded by the product API's exact `movie_exported_*` fields (see above). Original estimates:

| View | Region (x, y, w, h) | Notes |
| --- | --- | --- |
| Camera | 0, 0, 640, 480 | Instructor camera |
| Slides | ~746, 0, ~1067, 800 | 4:3, native size of the slides |
| Whiteboard | not in the MP4 | Separate image sequence (`aux_sources`); the black area is just empty |

The exact rectangles come from the product API.

## Player page DOM

- `video#tempvideoid` with `src` set to the MP4 URL above.
- Three visible `<canvas>` panels, plus a hidden 1920x800 canvas used as the
  source frame.
- `#sourcebar .source-buttons` buttons titled `Hide Video (1)`,
  `Hide Slides (2)`, `Show Whiteboard (3)`, with matching size buttons.
- Transcript rows: `.transcript-row > .transcript-time + .transcript-text`.

## Slide thumbnails

The player page lists slide-change thumbnails:

```text
https://s3.amazonaws.com/leccap.engin.umich.edu/media/<siteId>/<recordingPrefix>-<token>/t<n>.jpg
```

The observed folder is `1788294541-303-O-c7-r1a1OcbNm`: it shares the
recording ID prefix and adds a token. This lecture had 96 thumbnails, `t0`
through `t1213`.

- **`<n>` is not seconds.** The product API's `info.thumbnails` maps each
  `n` to seconds (`[1213, 4978]`). Solved.
- Thumbnails are 160x120, too small for OCR. Use the owner's slide PDFs for
  slide text, and video frames (slides region) if per-slide timing is needed.

## Personal use

These are personal study copies. Do not commit media, media URLs for specific
recordings, or transcripts to a public repository, and do not share them.
