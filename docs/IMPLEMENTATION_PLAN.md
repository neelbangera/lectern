# Lectern: technical implementation plan

How Lectern gets built. Product behavior is in [OVERVIEW.md](OVERVIEW.md);
facts about Leccap, Canvas, and S3 are in [LECCAP_NOTES.md](LECCAP_NOTES.md).
Where this plan and those facts disagree, re-check the facts and fix this
plan.

## 1. Constraints

- macOS 15+, Apple silicon (owner: M3, 24 GB). Swift 6.1 with **Command Line
  Tools only** (no full Xcode yet), so the app builds as a **Swift package**
  with `swift build`, and a script wraps the binary in a `.app` bundle (needed
  for Info.plist, a URL scheme if any, and Keychain access groups). If a
  feature truly needs Xcode, stop and say so.
- Owner uses Brave; nothing in the app depends on a browser.
- Never commit media, recording URLs, site keys, cookies, tokens, or
  transcripts to the `lectern` repo (see AGENTS.md). Test fixtures are
  synthetic or scrubbed.
- No Claude or cloud calls from the app or its scripts, with one exception:
  the lecture quiz (decided 2026-12-01), which the owner can turn off in
  Settings. Only `LecternQuiz` calls Claude, and only through the owner's
  installed Claude Code CLI with their Claude login (no API key):
  `claude -p --model <alias> --effort <level> --tools "" --setting-sources ""
  --strict-mcp-config --no-session-persistence --output-format json
  --system-prompt <rules> --json-schema <schema>`, with the prompt on stdin,
  run in an empty folder in Caches so no `CLAUDE.md` is read. So: no tools, no
  settings, no MCP servers, no saved session, and a reply held to a JSON
  schema. What's sent: to write questions, the lecture's title, timed
  transcript, slide-change times, and its slide text when the deck is known;
  to grade, the question, its key points and model answer, the transcript
  part it covers, the viewer's earlier tries, and the new answer. Never video,
  audio, sign-ins, or the library.
- Third-party Swift dependencies only where they clearly pay off (see §11).

## 2. Architecture

```text
┌──────────────────────────── LecternApp (SwiftUI) ────────────────────────────┐
│ Onboarding · Library · Player window · Settings · Sign-in sheets             │
└───────┬───────────────┬───────────────┬───────────────┬───────────────┬──────┘
        │               │               │               │               │
  LecternPlayer   LecternLibrary   LecternWorker    LecternLeccap   LecternSlides
  AVFoundation    local store +    job queue,       Canvas + Leccap Google Drive
  panels,         lectern-library  scheduler        session/clients OAuth, sync,
  whiteboard,     git mirror           │                            PDF text
  captions             │               │
                       └───────┬───────┘
                        LecternTranscripts
                        Leccap captions, cleanup fixes,
                        Parakeet helper (tools/parakeet)
                               │
                          LecternCore
              models · naming · section/junk rules · settings
```

Modules are Swift package targets under `Sources/`, each with one job and a
README. `LecternCore` has no I/O and is used by everything. Only `LecternApp`
knows about SwiftUI.

**`LecternQuiz`** (the lecture quiz, outside the diagram) depends only on
`LecternCore`, where the shared quiz types live (`Models/Quiz.swift`). It
runs Claude Code (`ClaudeCodeRunner`), writes a lecture's checkpoints
(`ClaudeQuizWriter`, Opus at high effort by default, 10 min limit), grades
answers (`ClaudeQuizGrader`, Sonnet at low effort by default, 90 s limit;
Settings picks each model and effort, a `ClaudeChoice`), and
keeps quizzes and the outcome log in `Application Support/Lectern/quizzes`
(`QuizStore`). `LecternPlayer` owns the card and when playback stops
(`QuizSession`); it sees only the `QuizGrading` protocol. `LecternApp` joins
them: `QuizService` returns the saved quiz while its transcript fingerprint
matches, otherwise writes one (once per recording, even with two callers),
and reads the models from Settings at the moment of each call.

## 3. Data model (`LecternCore`)

- **Course**: Canvas id, code (`EECS 484`), slug (`eecs484`), term (`Fall
  2026` / `fall-2026`), Leccap `sitekey`, followed flag, chosen discussion
  section (`nil` = all, `"none"` = lectures only, or a three-digit section),
  Drive slide folder id, known sections (with usual weekday and time).
- **Recording**: Leccap id, `rk` (player key), course, raw title, `fileUnder`,
  start timestamp, duration, kind (lecture/discussion), section, junk flag,
  hidden flag, derived number and topic, owner rename override, caption
  status, transcript state (`none` → `temporary` → `final`).
- **PlaybackInfo** (from the product API, cached): MP4 URL, video and slides
  rectangles (from `movie_exported_*`), slide-change times, whiteboard image
  list with times, caption list.
- **TranscriptSegment**: start, optional end, text, source (`leccap`,
  `parakeet`), with a change log from cleanup.
- **SlideDeck**: Drive file id, modified time, covered lecture numbers (a
  range like 7–8), PDF path, extracted text path, topic.

Naming rules (pure functions, heavily tested, ported from the extension's
`identity-derivation.ts`):

1. Kind and section from `fileUnder`: `Lecture - 001` / `Discussion - 012`,
   or `EECS 491 011` without a kind word, where 001–009 = lecture and 010+ =
   discussion.
2. Junk: titles matching `DISREGARD`, `Empty Lecture`, `Empty Discussion`
   (case-insensitive), or very short duration. Junk takes no number.
3. Lecture number: leading number in the title if present, otherwise date
   order among non-junk lectures. Discussion number: date order within the
   section.
4. Topic: title text after the number without the trailing instructor name;
   else the topic of the slide deck covering that number; else "Untitled"
   (renamed automatically when slides arrive).
5. Display: `EECS 484 · Lecture 05 · Topic`; subtitle `Tue Sep 15 ·
   Almomani` or `Fri Sep 11 · Section 012`. Library id
   `eecs484/fall-2026/lecture/005` and `eecs484/fall-2026/discussion/012/01`.
6. Owner renames override the display name and survive refreshes.

## 4. Leccap and Canvas (`LecternLeccap`)

**Session.** One persistent `WKWebsiteDataStore(forIdentifier:)` shared by a
visible sign-in window and a hidden "worker" `WKWebView`.

- Sign-in window opens `https://umich.instructure.com/`. The owner signs in
  (Okta and Duo). Success = Canvas API responds 200.
- Leccap requests run **inside the hidden WebView** with
  `callAsyncJavaScript("fetch(...)")` from a page on
  `leccap.engin.umich.edu`, so Cloudflare and cookies behave like a browser.
  Try copying cookies into `URLSession` as an optimization later; keep the
  WebView path as the fallback.
- Session expiry is detected by a response that isn't JSON or redirects to
  `okta.umich.edu`. Then the app shows "Sign in again".

**Canvas.**
- `GET /api/v1/courses?enrollment_state=active&include[]=term&per_page=50`,
  strip the `while(1);` prefix. Keep courses whose tabs
  (`/api/v1/courses/<id>/tabs`) include the "Lecture Recordings" external
  tool (id `1262`; match by label too in case the id changes).

**First contact per course.**
- Load `/courses/<id>/external_tools/1262` in the hidden WebView. Canvas
  signs the LTI 1.1 POST to `leccap_api/lti`, which sets the Leccap session.
  Parse `var recordings = [...]` from the tool frame (or fetch the site
  page). Call the product API for any one recording to get `sitekey`. Store
  it.

**Discovery** (on launch, then every few hours; one course at a time):
- Fetch `/leccap/site/<sitekey>`, extract `var recordings` JSON, upsert
  recordings, and apply section, junk, and naming rules.
- New followed recordings → enqueue jobs (§6).

**Product API.**
- `GET /leccap/player/api/product/?rk=<rk>` → `PlaybackInfo`. Cache per
  recording and refresh when captions are not yet `ready`.
- Never call `statsURL` (view tracking).

**Politeness.** At most one request in flight to Leccap, small delays,
exponential backoff on errors, no crawling beyond followed courses.

## 5. Player (`LecternPlayer`)

- One `AVPlayer` with an `AVURLAsset` on the S3 MP4 (fast-start; range
  requests work; about 1.4 Mbps).
- **Panels:** camera and slides are crops of the same frame. Preferred
  approach: one `AVPlayerLayer` per panel attached to the same player, with
  `contentsRect` set to the normalized rectangle from `PlaybackInfo` (verify
  it decodes once and stays in sync). Alternative: `AVPlayerItemVideoOutput`
  feeding Core Image or Metal to draw each crop. Pick in the prototype and
  record why.
- The slides rectangle is 1280×800 with a 4:3 image letterboxed inside;
  trim or match the background.
- **Whiteboard:** separate time-coded JPEG sequence (3166×847, about every
  3 s) from S3. Show the latest image at or before the current time, prefetch
  a few ahead, keep a small memory and disk cache. Hidden when the recording
  has none.
- **Layout:** SwiftUI split views with draggable dividers; show/hide per
  panel; "make big" swaps; keys 1/2/3; remember layout per course.
- **Transcript panel:** list of segments; highlight via periodic time
  observer; auto-scroll unless the user scrolled recently; click to seek.
  Shows "temporary" or "final".
- **Captions overlay** from the same segments.
- **Controls:** play/pause, seek bar, ±10 s, speed 1×–2×, keyboard shortcuts.

## 6. Background work (`LecternWorker`)

A durable job queue (in the local database) with retries and backoff, modeled
on the extension's Go uploader queue. Jobs:

| Job | Trigger | Does |
| --- | --- | --- |
| `discover(course)` | launch, timer, manual refresh | fetch site page, upsert recordings |
| `resolve(recording)` | new recording | product API → PlaybackInfo |
| `fetchAudio(recording)` | resolved, followed | download audio track from S3 (ffmpeg `-vn -c:a copy`, or AVFoundation export), compress to speech quality |
| `transcribeTemp(recording)` | audio ready, no final transcript | run Parakeet helper, then cleanup → temporary transcript |
| `checkCaptions(recording)` | timer while caption status not ready | re-fetch product API |
| `finalizeTranscript(recording)` | captions ready | cleanup Leccap captions → final transcript, replace temporary |
| `syncSlides(course)` | launch, before lecture times, timer | Drive folder listing → download new/changed → convert → extract text → vocabulary refresh |
| `publish(change)` | final transcript, slides, rename | write files into `lectern-library`, commit, push |

Scheduling: on launch, then every few hours; extra slide checks shortly
before each course's usual lecture time (learned from recording times). The
app's `Pipeline` actor runs its cycle while the app is open, not through
`NSBackgroundActivityScheduler`. No launch agent in v1.

## 7. Transcripts (`LecternTranscripts`)

- **Cleanup pipeline** (port of `transcription/fix_transcript.py` to Swift,
  same behavior, same test cases):
  1. repeat filter (3+ word phrase repeated 3+ times in a row, or 1–2 words
     5+ times → one copy),
  2. vocabulary check against the course glossary with guards (fuzzy match,
     skip common English words),
  3. `corrections.tsv` replacements.
  Output: segments plus a change log.
- **Vocabulary** (port of `transcription/context.py`): from slide text, rank
  distinctive terms, names, and acronyms → `glossary.txt`, per-lecture term
  lists, `names.txt`. `corrections.tsv` is owner-edited and never
  overwritten.
- **Temporary transcript:** `tools/parakeet/` is a small Python helper run
  with `uv run` (`parakeet-mlx`, model `parakeet-tdt-0.6b-v2`). It takes an
  audio path and writes JSON segments with word timestamps. The app spawns it
  as a subprocess with a timeout. A native MLX Swift port is a later option,
  not v1.
- Leccap captions come from `PlaybackInfo.captions`
  (`{text, intime, outtime}`).
- Until the Swift port lands, the Python scripts in `transcription/` stay the
  reference implementation.

## 8. Slides (`LecternSlides`)

- **Google sign-in:** OAuth 2.0 with PKCE via `ASWebAuthenticationSession`
  (or a loopback redirect on `127.0.0.1` if a custom URL scheme is awkward
  without Xcode). Tokens in a private file
  (not the Keychain, which prompts after every ad hoc rebuild). Needs a Google Cloud project with
  the Drive API and a desktop or iOS/macOS client id (setup steps in
  `docs/SETUP.md`).
- **Scope:** narrowest that can read the instructor's shared folders, likely
  `drive.readonly`. Confirm during setup whether the owner-only app stays
  signed in or Google's testing mode forces a re-sign-in every 7 days, and
  record the result.
- **Folder choice:** in Settings, per course, paste or pick the Drive folder.
- **Sync:** list files (`files.list` with `'<folder>' in parents`), compare
  `modifiedTime` with stored state (same idea as `.drive-sync.json`),
  download new or changed ones. Google Slides → export as PDF; `.pptx` →
  convert with LibreOffice if installed (as `drive_sync.py` does), or ask the
  owner to install it.
- **Text extraction:** PDFKit (`PDFDocument.page(at:).string`) → Markdown
  with `## Slide N` per page.
- **Naming:** map instructor file names (`lec06-RA.pdf`,
  `lec07-lec8-SQL.pdf`) to `06-relational-algebra.pdf` and
  `07-08-sql.pdf`, with covered lecture numbers. Owner can correct the
  mapping.

## 9. Local store and `lectern-library` (`LecternLibrary`)

**Local state:** `~/Library/Application Support/Lectern/`

```text
lectern.sqlite        courses, recordings, playback cache, jobs, settings, renames,
                      transcripts (temporary and final; a temporary one never replaces a final one)
audio/<course>/<id>.m4a        disposable
slides/<term>/<course>/        slide decks and their text
context/<term>/<course>/       vocabulary, glossary, corrections.tsv
cache/whiteboard/...           image cache, size-limited
logs/                          no transcript text, no tokens
```

**Content store:** `~/Documents/lectern-library` (git checkout of
`neelbangera/lectern-library`), layout as in
[COURSE_REPO.md](COURSE_REPO.md):

```text
<term>/<course>/README.md
<term>/<course>/lectures/NN-topic.md
<term>/<course>/discussions/<section>/NN-topic.md
<term>/<course>/slides/NN-topic.pdf + .md
<term>/<course>/readings/ notes/ context/
```

- Lecture files: YAML front matter (course, term, kind, number, topic, date,
  instructor, duration, slides, slide_text, transcript_source) then
  `## Transcript` with `[mm:ss]` lines.
- Generated `README.md` per course and at the root.
- **Publish:** write files, `git add`, commit with a clear message, `git
  push`. Shells out to `/usr/bin/git` using the owner's existing GitHub
  credentials (the `gh` credential helper is set up on this Mac); fall back to
  a fine-grained token in the Keychain. Pushes are batched and debounced, and
  retried when offline.
- Only final transcripts and the chosen discussion section are published.
  Renames move files (`git mv`) and update indexes.
- **Migration** (one time, a tool command): import
  `~/Documents/lecture-transcripts` (read only), merge plain and timestamped
  transcripts, map to standard names, attach slides and extract text, write
  front matter, generate indexes, push. Then the owner archives
  `lecture-transcripts` on GitHub.

## 10. App shell (`LecternApp`)

- Windows: Library (sidebar of courses, list of recordings), Player (one per
  recording, or reuse), Settings.
- Onboarding flow: UMich sign-in → course selection → discussion section per
  course → Google sign-in and slide folders → initial discovery progress.
- Banners: new course or section needs a choice, sign-in expired, Drive
  re-sign-in needed, push failing.
- Settings: courses followed, discussion section, slide folder, show hidden,
  library path, sign-out buttons, "Open lectern-library on GitHub", and
  Lecture questions (on or off, grading and question models and their
  efforts, Check Claude Code).

## 11. Dependencies

- Apple frameworks: SwiftUI, AVFoundation, AVKit, WebKit,
  AuthenticationServices, PDFKit, Security (Keychain), SQLite3.
- **Database: GRDB.swift 7** (decided 2026-10-31; SQLite wrapper with
  migrations and Codable records). Verified to build with Command Line Tools
  in M0. Only `LecternLibrary` depends on it. SwiftData is avoided (macro and
  Xcode uncertainty).
- **Tests: Swift Testing** (`import Testing`, `@Test`, `#expect`). XCTest is
  not available with Command Line Tools only.
- **External tools:** `ffmpeg` (Homebrew, installed), `uv` (installed) for the
  Parakeet helper, `git`, optional LibreOffice for `.pptx`.
- Check at launch for missing tools and show a clear message.

## 12. Testing

- `Tests/` mirrors modules. Unit tests for naming rules (both `fileUnder`
  formats, junk, numbering, topics from slides), cleanup (repeat filter,
  vocabulary guards, corrections), Leccap JSON parsing, front matter and index
  generation, slide name mapping.
- **Fixtures** in `Tests/Fixtures/` are synthetic or scrubbed: no real site
  keys, recording keys, URLs, emails, or transcripts. Real captures stay in
  `media/` (ignored) for manual checks.
- Port the extension's identity test cases.
- Manual checklist per milestone (play a lecture, sign-in expiry, new
  recording appears, temporary → final swap, publish to `lectern-library`).

## 13. Milestones

Task-level breakdown for agents: [ORCHESTRATION.md](ORCHESTRATION.md).

Each is a mergeable unit, roughly in order; ★ marks ones that can run in
parallel in separate T3 Code worktrees.

| # | Milestone | Done when |
| --- | --- | --- |
| M0 ✅ | **Skeleton:** `Package.swift`, empty targets, `tools/build-app.sh` makes `Lectern.app`, smoke tests (done 2026-10-31) | `swift build` and `swift test` pass; app opens an empty window |
| M1 ★ ⏳ | **Player prototype** ([PLAYER_PROTOTYPE.md](PLAYER_PROTOTYPE.md)) from a local config and a saved product response | streams lecture 01 with camera, slides, whiteboard panels and a clickable transcript |
| M2 ★ ✅ | **Core rules:** models, naming, section and junk rules, with tests | all naming cases from both courses pass |
| M3 ★ ✅ | **Transcript cleanup in Swift** + vocabulary builder, matching the Python output on lecture 01 | same changes as `fix_transcript.py` |
| M4 ⏳ | **Leccap session and discovery:** sign-in window, Canvas courses, LTI first contact, site page parsing, product API | the library lists real EECS 484 and 491 recordings with correct names |
| M5 ⏳ | **Local store and worker:** database, job queue, scheduler, onboarding including the section prompt | relaunching keeps state; new recordings get jobs |
| M6 ⏳ | **Transcripts end to end:** audio fetch, Parakeet helper, temporary → final swap | a fresh recording shows a temporary transcript, then the final one |
| M7 ★ ⏳ | **Slides:** Google sign-in, folder sync, conversion, text extraction, topic and vocabulary refresh | new slides appear and fill "Untitled" topics |
| M8 ⏳ | **Library publishing:** writer, indexes, git push, migration from `lecture-transcripts` | `lectern-library` on GitHub has both courses in the new layout |
| M9 ⏳ | **Polish:** settings, banners, error states, layout memory | daily use without touching Terminal |
| M10 | **Later:** VLC/IINA export (`.mkv` with captions and slide chapters), offline downloads | — |

Status: ✅ done; ⏳ built and tested with fakes, with the real-run checks still
open (the Status table and "Manual checks" in [ORCHESTRATION.md](ORCHESTRATION.md)).
The caption overlay in §5 isn't built, and no card covers it yet. Layout memory
(M9) is in: T-29. M10 hasn't started.

## 14. Risks

| Risk | Mitigation |
| --- | --- |
| Leccap or Canvas changes (API shape, LTI tool id, S3 becoming private) | parsing isolated in `LecternLeccap` with fixture tests; WebView fallback for media; clear error banner |
| Cloudflare blocks non-browser requests | all Leccap calls through the hidden WebView |
| Okta session expires often | detect and prompt; measure real lifetime |
| Google restricted scope forces weekly re-sign-in | find the narrowest scope; accept a weekly prompt if needed |
| Multiple `AVPlayerLayer`s don't stay in sync or decode twice | Video Output + Core Image/Metal alternative |
| Python helper fragility (uv, model download) | launch-time checks; temporary transcript is optional, so Leccap's final transcript still arrives |
| Command Line Tools limits (bundle, signing, Keychain) | build script; install Xcode if blocked |
| Publishing copyrighted course material | repository stays private; never published elsewhere |
