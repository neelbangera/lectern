# Library and ingest plan

Owner requirements (2026-10-31):

1. **Never open Leccap.** Lectern finds new recordings and plays them by
   itself. Opening the app is enough.
2. **Standardized lecture names,** so it's obvious what is playing.
3. **Favorite discussion section:** per course, show only the discussion
   section the owner picks.

## What Leccap exposes

Researched live on 2026-10-31; full details in
[LECCAP_NOTES.md](LECCAP_NOTES.md) ("Leccap API"). In short:

- **Canvas API** (`/api/v1/courses`, `/api/v1/courses/<id>/tabs`) lists
  courses and their "Lecture Recordings" tab (external tool `1262`), which is
  an LTI launch into Leccap.
- **Course site page** (`/leccap/site/<sitekey>`, or the LTI response)
  embeds `var recordings = [...]` JSON: id, title, Unix timestamp, `fileUnder`
  (section), captions flag, and player key `rk`.
- **Product API** (`/leccap/player/api/product/?rk=<rk>`) returns the MP4 name,
  exact layout rectangles, slide-change times, the whiteboard image sequence,
  and Leccap's captions.
- Sign-in is UMich Okta (Duo), held in a `PHPSESSID` cookie. Leccap is behind
  Cloudflare. S3 media is public.

## Ingest: Lectern talks to Leccap directly

The extension is no longer required for ingest.

1. **Sign in once inside Lectern.** A `WKWebView` window with a dedicated,
   persistent `WKWebsiteDataStore` opens Canvas. The owner signs in (UMich
   Okta and Duo). When a session expires, Lectern shows "Sign in again" and
   repeats this. It never stores the UMich password.
2. **Courses from Canvas.** Call `/api/v1/courses?enrollment_state=active&include[]=term`
   (strip the `while(1);` prefix), keep current-term courses whose tabs
   include "Lecture Recordings" (tool `1262`), and let the owner confirm which
   to follow.
3. **First contact per course.** Load `/courses/<id>/external_tools/1262` in the
   WebView. Canvas signs the LTI launch, which also signs Lectern in to Leccap.
   Read the embedded `recordings` JSON, call the product API for one
   recording, and store the course's `sitekey`.
4. **Discovery.** On launch and a few times a day, fetch
   `/leccap/site/<sitekey>` per course, parse `var recordings`, and add new
   ones. If the response is the Okta sign-in instead, redo step 3 (or ask the
   owner to sign in). One course at a time, no rapid polling.
5. **Resolve each new recording** with the product API: MP4 URL, layout,
   thumbnails with times, whiteboard images, and Leccap captions (kept as the
   baseline transcript). Skip recordings filtered out by the section choice or
   junk rules.
6. **Process:** download and compress the audio, and keep it. Run Parakeet
   v2 on it plus the free fixes for a temporary transcript. When Leccap's
   captions are ready (`captionStatus: ready`; a few hours after the lecture),
   run the free fixes and replace the temporary transcript. Recheck recordings
   without captions on later refreshes. The video stays streamed.
7. **Networking:** make Leccap requests through the WebView (or with its
   cookies) because of Cloudflare. Test whether `URLSession` with copied
   cookies is accepted before relying on it. S3 downloads can use plain
   `URLSession`. Never call the player's view-tracking `statsURL`.

Reuse the extension's logic (`identity-derivation.ts`, `leccap-parser.ts`,
`course-config.ts` and its fixtures) by porting it to Swift, with the same
test cases.

## Standard naming

Leccap titles are only a hint. Identity comes from course, term, kind,
section, and date, numbered by Lectern.

| Kind | Display name | Subtitle | Library ID |
| --- | --- | --- | --- |
| Lecture | `EECS 484 · Lecture 05 · Mapping ER to Relational` | `Tue Sep 15 · Almomani` | `eecs484/fall-2026/lecture/005` |
| Discussion | `EECS 484 · Discussion 01 · ER Diagrams` | `Fri Sep 11 · Section 012` | `eecs484/fall-2026/discussion/012/01` |

Rules:

- **Kind and section come from `fileUnder`,** never the title. Two formats
  exist: `Lecture - 001` / `Discussion - 012` (EECS 484), and
  `EECS 491 011` with no kind word (EECS 491). When the word is missing, use
  the section number: 001–009 are lectures, 010 and up are discussions.
- **Lecture number:** use the title's leading number (`05 …`) when present;
  otherwise number by date order among that course's non-junk lectures.
  EECS 491's titles are all `Lecture recorded on <date>`, so it relies
  entirely on date order. Must agree
  with the numbering in `~/Documents/lecture-transcripts` (`eecs484/005.md`)
  and the extension's identity rules.
- **Topic:** the title's text after the number, without the trailing
  instructor name. If the title has no topic (`Lecture recorded on …`), take
  it from the slide deck covering that lecture number (for example
  `lec06-RA.pdf` / `006-relational-algebra.pdf` gives "Relational Algebra").
  Slides are posted before each lecture, so Lectern fetches them itself (see
  below) instead of waiting for the daily sync. If the deck isn't there yet,
  show "Untitled" and rename once it appears.
- **Discussion number:** order within that section by date, skipping hidden
  recordings. Topic from `slides/discussions/` where it matches.
- **Hide junk:** recordings titled like `DISREGARD`, `Empty Lecture`, or
  `Empty Discussion`, or very short recordings (product API duration), are
  hidden by default (still reachable under "Show hidden"). They don't take a
  lecture number.
- Instructor name goes in the subtitle, not the title.
- The owner can rename any item; the override is kept across refreshes.

## Favorite discussion section

- **Asked up front, like the extension's "preferred discussion section"**
  setting (`preferredDiscussionSection` in `course-config.ts`: optional,
  three digits, empty means every section):
  - **First launch:** after sign-in and course selection, Lectern shows one
    setup screen listing each followed course with more than one discussion
    section, asking "Which discussion section do you attend?" Options: each
    section, **All sections**, or **None (lectures only)**.
  - **New course or new section:** when a course is added, or a section shows
    up that wasn't offered before, Lectern asks again for that course only (a
    small banner, not a blocking dialog).
  - **Changeable anytime** in Settings, per course.
  - A course with exactly one recorded section skips the question.
- Per course, the setting is **Discussion section: [All] / 011 / 012 / …**, filled
  from the sections in the `recordings` JSON, labeled with the usual day and
  time from their timestamps (for example `012 · Fri 12:30`). EECS 491 has six
  discussion sections (011–016, mostly Fridays; two share Fri 12:30), so
  show the section number too.
- When set, the library shows only that section's discussions; others are
  neither listed nor processed (no audio download or transcript cleanup). A "Show
  all sections" toggle reveals them when needed, for example after missing a
  week.
- Lectures are unaffected. A course with only one recorded section needs no
  choice.

## Slides: fetched by Lectern

Today slides arrive in `~/Documents/lecture-transcripts` through a **daily**
sync (`scripts/drive_sync.py`, driven through the Google Drive connector). The
source is the instructor's **Google Drive** files (for example `lec06-RA.pdf`,
with Drive file IDs in `.drive-sync.json`).

- An anonymous download of one of those files returned an HTML page, not the
  PDF, so the files need a Google sign-in (probably shared with UMich
  accounts only).
- Lectern should check for new slides itself, on launch and before each
  lecture, so topics and vocabulary are ready when the recording lands.
- **Decided (owner, 2026-10-31): Google Drive sign-in inside Lectern.**
  - Sign in with Google once (in-app browser window, PKCE OAuth), read-only
    Drive access, token in the Keychain. The owner picks each course's slide
    folder once (a course setting).
  - Lectern checks those folders on launch and before each lecture, downloads
    new or updated files (converting PowerPoint to PDF as `drive_sync.py`
    does), extracts slide text, and adds them to the library and
    `lectern-library`.
  - Needs a free Google Cloud project with the Drive API enabled and a macOS
    OAuth client. Full read-only Drive access is a "restricted" scope: confirm
    during setup whether the owner-only app can stay signed in, or whether
    Google's testing mode forces a re-sign-in every 7 days, and pick the
    narrowest scope that can read the instructor's shared folders.
  - Replaces the daily `drive_sync.py` routine once working.
- Wherever they come from, keep the same naming (`NNN-topic.pdf`, lecture
  ranges like `002-003-…`) so `lecture-transcripts` and Lectern agree.

## Browser research (done)

Done on 2026-10-31 with the `chrome-devtools` MCP server (installed at user
scope; it drives **Brave** with a dedicated profile at
`~/.cache/chrome-devtools-mcp/brave-profile`, headers redacted, file access
limited to `~/Documents/lectern/media`). The owner signed in once. Raw
responses are in `~/Documents/lectern/media/har/` (git-ignored; they contain
personal data). Findings are in [LECCAP_NOTES.md](LECCAP_NOTES.md).

## Still needed

- How long a Leccap sign-in lasts before Duo is required again (learned by
  use).
- The slide source choice (Google Drive sign-in or a more frequent sync).
- Whether `URLSession` gets past Cloudflare with the WebView's cookies.
