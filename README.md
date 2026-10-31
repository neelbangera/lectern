# Lectern

A personal Mac app for rewatching University of Michigan lecture recordings.
Lectern keeps your lectures in Google Drive, plays them in its own player with
resizable camera, slides, and whiteboard panels, and transcribes them itself
with better accuracy than Leccap's built-in captions.

> Status: planning. No app code yet. See [docs/HANDOFF.md](docs/HANDOFF.md)
> for full context and next steps.

## Planned features

- **Library.** Lectures organized by course and term (for example
  `eecs484/fall-2026/001`), stored in Google Drive and cached locally.
- **Player.** Leccap records every view into one tiled video. Lectern plays
  that single file and crops it into separate camera, slides, and whiteboard
  panels you can resize and rearrange. All panels stay in sync.
- **Slide navigation.** Chapters and a clickable slide strip, from the slide
  PDFs matched to the video.
- **Transcription.** Local Whisper on Apple silicon, primed with per-course
  vocabulary built from the slide PDFs (see docs/TRANSCRIPTION.md), with an optional LLM cleanup pass.
  The transcript is searchable, and clicking a line jumps to that moment.
- **Export for VLC.** A `.mkv` with embedded subtitles and slide chapters for
  watching in VLC or IINA, offline or on other devices.

## How lectures get in

```text
Leccap lecture page (Brave, signed in)
  -> lecture-transcripts-extension: identifies course/term/lecture/date,
     reads the video URL and slide thumbnails, hands off metadata only
  -> Lectern background worker: downloads the MP4, extracts audio,
     transcribes, uploads to Drive
  -> Lectern library and player
```

The browser side reuses the existing
[lecture-transcripts-extension](../lecture-transcripts-extension), which
already parses Leccap pages. See [docs/LECCAP_NOTES.md](docs/LECCAP_NOTES.md)
for what is known about Leccap's media.

## Build order

1. **Transcription benchmark.** Compare local Whisper against Leccap's
   transcript on a real lecture to confirm "better" is real.
2. **Local-first player.** Open a folder of lecture MP4s, crop the views into
   panels, transcribe, and show a clickable transcript.
3. **Drive sync.** `drive.file` scope with the Google Picker, resumable uploads,
   and a local cache.
4. **Leccap ingest.** Extend the extension to send video URLs and slide
   timestamps to Lectern.
5. **VLC export.**

## Open decisions

- **App framework.** Swift/SwiftUI (native, best video performance, Mac only)
  or Tauri (web UI, easier to port later).
- **Transcription.** Local and free, or a paid cloud API.
- **Storage.** About 860 MB per 80-minute lecture as delivered. A semester can
  exceed 100 GB, so plan paid Drive storage or re-encode to a smaller size.
- **Layout source.** Where Leccap's player gets the crop rectangles for each
  view (see the notes).

## Reuse from lecture-transcripts-extension

- Leccap parsing: `leccap-parser.ts`, `identity-derivation.ts`,
  `course-config.ts`, and the real-page test fixtures.
- Uploader plumbing: durable SQLite queue, retry, hash dedupe, Keychain
  storage, sanitized logging, native messaging host.
- Saved Leccap transcripts in the `lecture-transcripts` GitHub repository, as a
  benchmark baseline.
