# Handoff: planning session, 2026-10-31

Context from the first planning session (run from
`lecture-transcripts-extension`). A new session should read this, then
[README.md](../README.md) and [LECCAP_NOTES.md](LECCAP_NOTES.md).

## What the owner wants

A personal macOS app, **Lectern**, that:

1. Plays University of Michigan Leccap lecture recordings in its own player.
   Like Leccap, the camera, slides, and whiteboard views are separate panels
   the viewer can resize and rearrange.
2. Shows better transcripts than Leccap's built-in captions (decided: Leccap's
   transcript cleaned up with free local fixes).
3. Keeps a lasting library of lectures (audio and transcripts) organized by
   course.

Related wishes: an "Export for VLC" option, and working with several Claude
sessions in parallel through **T3 Code** (free, open source, uses the existing
Claude subscription, one git worktree per agent).

## Decisions made

- Name and folder: `lectern`, at `~/Documents/lectern`, separate from
  `lecture-transcripts-extension`.
- **App framework: Swift/SwiftUI, macOS only.** No iOS, Windows, or web
  version. The player is built on AVFoundation: one `AVPlayer`, one cropped
  view per panel.
- **The owner never opens Leccap.** Lectern signs in itself (in-app UMich
  Weblogin and Duo), discovers new recordings, and names them by a standard
  scheme, with a per-course favorite discussion section. The extension is not
  needed for ingest; its parsing logic gets ported to Swift. See
  [LIBRARY_AND_INGEST.md](LIBRARY_AND_INGEST.md).
- Player approach: keep Leccap's **single composite MP4** and crop it into
  panels at playback time. Don't split it into separate files.
- **Storage plan, no Google Drive** (Drive was dropped):
  - Video is **streamed** from the Leccap S3 URL (fast-start MP4). Downloading
    a lecture or course for offline use is an optional later feature.
  - Each lecture's **audio is downloaded once, compressed** to speech quality
    (about 15–20 MB), and **kept**, for re-transcription and in case UMich
    removes or locks the video.
  - **Transcripts and metadata are kept.** All local, a few GB per semester.
- VLC and IINA are for an **export** (`.mkv` with subtitles and slide
  chapters), not the main player.
- LangChain is not the right tool for this. It's for building apps on the paid
  API, not for orchestrating Claude Code sessions.

- **Transcription: Leccap's transcript plus free local fixes** (repeat
  filter, slide-vocabulary check, hand corrections). No model and no cloud or
  Claude calls for now. Leccap's transcript appears a few hours after the
  lecture; until then a local Parakeet v2 transcript (with the same fixes)
  is shown and then replaced. See [TRANSCRIPTION.md](TRANSCRIPTION.md).
- **Discussion section** is chosen by a prompt at first launch (and when a
  course or section is new), changeable in Settings, as in the extension.

- **Lectern organizes all course files** (transcripts, slides with
  extracted text, readings, notes, metadata) and mirrors the text and slides
  to a **new** private GitHub repo, `lectern-library`, for AI chats to read, with only the chosen
  discussion section. `lecture-transcripts` is archived after migration. See [COURSE_REPO.md](COURSE_REPO.md).

- **Slides: Google Drive sign-in inside Lectern** (read-only), replacing the
  daily sync (see LIBRARY_AND_INGEST.md).
- **No notes, summaries, or flashcards.**
- **No backup needed for local audio.** It's disposable; transcripts and
  slides live in `lectern-library` on GitHub anyway.

- **No in-app search.** The owner searches with AI chats over
  `lectern-library` instead.

## Still undecided (ask the owner)

Nothing major. Remaining unknowns are technical (see LIBRARY_AND_INGEST.md
"Still needed").

## Materials still needed from the owner

- **A lecture that uses the whiteboard,** ideally from another course or room,
  to confirm the bottom-left region and whether layouts differ by room.
- Any known Leccap mishearings (optional). Slides and transcripts are
  already in `~/Documents/lecture-transcripts`.

## Key findings

All details are in [LECCAP_NOTES.md](LECCAP_NOTES.md). In short:

- **Leccap API found** (2026-10-31): Canvas course list and "Lecture
  Recordings" LTI tab, the course page's embedded `recordings` JSON, and the
  product API with the MP4 name, exact layout, slide times, whiteboard images,
  and captions. The whiteboard is a separate image sequence, not part of the
  MP4.

- Each lecture is **one public S3 MP4** (1920x800 H.264 at 30 fps, AAC stereo,
  supports range requests). There's no stream and no sign-in needed (as of
  2026-10-31).
- The MP4 is a **fixed composite** of all views. Viewer settings like "max
  slide size" are applied in the browser and never change the file.
- **Slide-change thumbnails** `t<n>.jpg` exist, but `<n>` is not seconds and
  they are 160x120. Slide text comes from the owner's slide PDFs instead.
- The **recording ID starts with the Unix start time**, which matches the date
  on Leccap's course overview page.

## Transcription benchmark (stopped; decision made)

The owner stopped the benchmark early and decided on Leccap's transcript plus
free local fixes. Decision, partial results, and caveats are in
[TRANSCRIPTION.md](TRANSCRIPTION.md). Scripts and outputs are in
`media/benchmark/` (git-ignored), with `results.csv`. Don't rerun engines or
make Claude/cloud calls from scripts without asking the owner.

## Other local files (git-ignored)

- `media/leccap-pages/`: copies of the saved Leccap pages for this lecture.
  `open.html` and `closed.html` are the player page with the transcript open
  and closed. `EECS 484 - Fall 2026.mhtml` is the course overview page.
- `media/frames/`: frames at 10:00 and 60:00 showing the composite layout.

## Reusable code in `../lecture-transcripts-extension`

- `extension/src/leccap-parser.ts`, `identity-derivation.ts`, and
  `course-config.ts`: course, term, lecture number, date, and lecture versus
  discussion; overview-page parsing; URL canonicalization.
- `extension-tests/fixtures/`: real saved Leccap pages with expected results.
- `uploader/internal/{queue,retry,processor,auth,logging,host}` (Go): durable
  SQLite job queue, retry, hash dedupe, Keychain storage, sanitized logs,
  native messaging host. Native messaging caps each message at 1 MB, so send
  URLs and metadata only, never media.
- The owner's `lecture-transcripts` repository, cloned to
  `~/Documents/lecture-transcripts`, holds Leccap transcripts and slide PDFs
  for every course. Read only; see [TRANSCRIPTION.md](TRANSCRIPTION.md).
- `DESIGN.md`: color tokens with light and dark modes, if the two tools should
  look related.

## Next work

Card status and each card's known gaps are in
[ORCHESTRATION.md](ORCHESTRATION.md). Nothing has been pushed.

- **Done:** everything except the cards below.
- **T-11:** the player works in the debug app against the real lecture, through
  `tools/run-dev.sh` and **Dev > Open Test Lecture**. Not committed yet, and the
  owner's check by eye is still open; see [PLAYER_NOTES.md](PLAYER_NOTES.md).
- **Partly done, with fakes or stubs:** T-17, T-21, T-23, T-24, T-26. Their
  fake-testable gaps are finished; what's left needs T-25, or a real run now
  that T-16 and T-20 work.
- **T-20:** sign-in and the EECS 484 listing work in the built app, using the
  client ID in the ignored `media/dev/google-oauth.json`. On or after 2026-11-09,
  rerun the check in [Google/README.md](../Sources/LecternSlides/Google/README.md)
  and record whether Google forced a re-sign-in. Google stated 167 hours. Publishing
  the app should lift that limit (see [SETUP.md](SETUP.md)); after publishing and
  signing in again, the check should show no stated lifetime.
- **T-25:** code done and tested with fakes; see its Status row. Next is the
  owner's run of the IMPLEMENTATION_PLAN.md §12 checklist in the built app:
  Settings → library folder → Import (or Skip), then watch a lecture get a
  temporary and then a final transcript, and a publish.
- **After those:** the real T-17, T-21, and T-23 runs, then T-26's layout
  memory and documentation updates.
- **Try first:** `tools/run-dev.sh` opens the app with fake courses. Nobody
  has confirmed that window by eye yet.
- **Worker notes:** tell workers to finish and commit in the foreground, and
  run `swift build --build-tests` then `swift test --skip-build`. The Mac's
  sleep stalls long test runs.
- **Launching the app from a script:** a rebuilt app can block at launch on a
  Keychain dialog, because its ad hoc signature changes. Set `LECTERN_DEV_HOME`
  for checks that don't need the real sessions. Real responses can differ from
  the fixtures, so run new parsing on `media/` captures.

## Owner preferences

- Uses **Brave**, never Chrome (see [AGENTS.md](../AGENTS.md)).
- Plans before building. Explain feasibility and tradeoffs, then recommend.
- Media, recording URLs, and transcripts stay out of git.
