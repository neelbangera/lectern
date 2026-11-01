# Lectern

A personal macOS app for rewatching University of Michigan lecture
recordings. Lectern streams lectures from Leccap into its own player with
resizable camera, slides, and whiteboard panels, with cleaner transcripts than
Leccap's built-in captions.

> Status: planned, no app code yet. Read [docs/OVERVIEW.md](docs/OVERVIEW.md)
> (what it does) and [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md)
> (how it's built).

## Project structure

```text
Sources/          Swift package targets (app, core, Leccap, player, worker,
                  transcripts, slides, library); each folder has a README
Tests/            unit tests per target and synthetic fixtures
tools/            build script and the Parakeet helper
transcription/    Python reference for the transcript fixes
docs/             overview, implementation plan, research, briefs
media/            local test media and captures (git-ignored)
```

## Planned features

- **Library.** Lectures organized by course and term (for example
  `eecs484/fall-2026/001`).
- **Player.** Leccap records the camera and slides into one tiled video, plus
  a separate whiteboard image sequence. Lectern streams the video, crops it
  into camera and slides panels, adds the whiteboard panel, and lets you resize
  and rearrange them. All panels stay in sync.
- **Slide navigation.** Chapters and a clickable slide strip, from the slide
  PDFs matched to the video.
- **Transcripts.** Leccap's transcript, cleaned up for free on your Mac:
  repeated loops removed and course terms corrected using vocabulary from the
  slide PDFs (see [docs/TRANSCRIPTION.md](docs/TRANSCRIPTION.md)). Leccap posts
  it a few hours after the lecture; until then Lectern shows a temporary
  transcript made locally with Parakeet. Clicking a transcript line jumps to
  that moment.
- **Export for VLC.** A `.mkv` with embedded subtitles and slide chapters for
  watching in VLC or IINA.

## Storage plan

- **Video: streamed, not stored.** Lectern plays the Leccap MP4 straight from
  its S3 URL. The file is fast-start, so playback and seeking begin at once.
  Optionally, a lecture or whole course can be downloaded for offline use or
  safekeeping.
- **Audio: kept.** Lectern downloads each lecture's audio track once,
  compresses it to speech quality (about 15–20 MB per lecture), and keeps it.
  That keeps the lecture even if UMich removes or locks the video, and allows
  local transcription later if it's ever needed.
- **Transcripts and metadata: kept.** Text with timestamps, a few hundred KB
  per lecture.
- Everything lives locally, at a few GB per semester. The text and slides
  (not audio or video) are also mirrored to a private GitHub repository, `lectern-library`, so AI
  chats can use them as context (see [docs/COURSE_REPO.md](docs/COURSE_REPO.md)).

## How lectures get in

You never open Leccap. Lectern signs in once (UMich Okta and Duo, inside the
app), finds your courses on Canvas, checks them for new recordings, and handles
the rest:

```text
Lectern (signed in to Leccap)
  -> Canvas: your courses and their Lecture Recordings (Leccap) links
  -> Leccap course pages: new recordings, section, date
  -> Leccap product API: MP4, layout, slide times, whiteboard, captions
  -> background worker: keeps compressed audio, makes a temporary Parakeet
     transcript, then swaps in Leccap's cleaned transcript when it's ready
  -> library with standard names (video streamed from S3)
```

Details, including naming rules and the favorite-discussion-section setting,
are in [docs/LIBRARY_AND_INGEST.md](docs/LIBRARY_AND_INGEST.md). The
[lecture-transcripts-extension](../lecture-transcripts-extension) is no longer
needed for ingest; its Leccap parsing logic will be ported to Swift. See
[docs/LECCAP_NOTES.md](docs/LECCAP_NOTES.md) for what is known about Leccap.

## Build order

1. **Transcription benchmark.** Compare free transcription engines against
   Leccap's transcripts ([docs/TRANSCRIPTION.md](docs/TRANSCRIPTION.md)).
2. **Player prototype.** Stream a lecture, crop the views into resizable
   panels, show a clickable transcript
   ([docs/PLAYER_PROTOTYPE.md](docs/PLAYER_PROTOTYPE.md)).
3. **Leccap ingest.** In-app sign-in, course discovery, standard naming, and
   discussion section filter ([docs/LIBRARY_AND_INGEST.md](docs/LIBRARY_AND_INGEST.md)).
4. **Transcript cleanup and library.** Audio download and compression,
   running the free transcript fixes, and the course library.
5. **VLC export and offline downloads.**

## Decided

- **App framework:** Swift/SwiftUI, macOS only.
- **Transcription:** Leccap's own transcript plus free local fixes (repeat
  filter and slide-vocabulary check). Until Leccap's arrives, a temporary
  local Parakeet transcript is shown (see docs/TRANSCRIPTION.md).
- **Discussion section:** asked at first launch, changeable in Settings.
- **Never open Leccap:** Lectern signs in and finds recordings itself.
- **Storage:** video streamed from Leccap; audio kept locally with no backup
  (disposable); transcripts and slides mirrored to `lectern-library`.
- **Slides:** Google Drive sign-in inside Lectern (read-only).
- **Not planned:** notes, summaries, flashcards, in-app search (AI chats over
  `lectern-library` cover search).

## Reuse from lecture-transcripts-extension

- Leccap parsing: `leccap-parser.ts`, `identity-derivation.ts`,
  `course-config.ts`, and the real-page test fixtures.
- Uploader plumbing: durable SQLite queue, retry, hash dedupe, Keychain
  storage, sanitized logging, native messaging host.
- Slides and Leccap transcripts in `~/Documents/lecture-transcripts` (read
  only).
