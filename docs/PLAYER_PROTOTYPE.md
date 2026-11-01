# Player prototype brief

Build the first working piece of Lectern: a macOS SwiftUI player that streams
one Leccap lecture and shows its views as separate, resizable panels with a
clickable transcript. Read [HANDOFF.md](HANDOFF.md) and
[LECCAP_NOTES.md](LECCAP_NOTES.md) first.

## Goal

Prove the core experience works before building the library or ingest:

1. Stream the composite MP4 from its S3 URL with no full download.
2. Show the camera and slides regions as separate panels, all driven by
   **one** `AVPlayer` so they can't drift out of sync, plus a whiteboard
   panel fed by the time-coded image sequence.
3. Let the viewer show or hide each panel, resize them with draggable
   dividers, and rearrange them (at least: swap which view is large).
4. Show the transcript beside the video. The current line is highlighted as
   it plays, and clicking a line seeks there.
5. Basic controls: play/pause, seek bar, ±10 s skip, playback speed (1×–2×),
   and keyboard shortcuts (space, arrows, 1/2/3 to toggle panels like
   Leccap).

## Environment

- macOS 15.7 on Apple M3, **Swift 6.1 with Command Line Tools only; no full
  Xcode.** Build as a Swift package (`swift build`, `swift run`) with an
  executable SwiftUI target, minimum macOS 15. If something truly needs Xcode
  (an `.app` bundle with Info.plist, entitlements), say so instead of working
  around it badly. A small script that wraps the binary in an `.app` is fine.
- Use the planned structure: `Package.swift` at the repository root, player
  code in `Sources/LecternPlayer`, the window in `Sources/LecternApp`, shared
  models in `Sources/LecternCore` (see each folder's README and
  IMPLEMENTATION_PLAN.md, milestones M0 and M1). No third-party dependencies
  unless clearly needed.
- The owner uses Brave, never Chrome, for anything browser-related.

## Test lecture

EECS 484 Fall 2026, lecture 01. **Don't commit its URL** (see `AGENTS.md`).
Read it at runtime from an ignored local config, for example
`~/Documents/lectern/media/dev/lecture.json`:

```json
{
  "title": "EECS 484 · 01 Intro, Almomani",
  "videoURL": "<S3 URL>",
  "product": "/Users/neel/Documents/lectern/media/har/product.network-response"
}
```

Create that file during setup. Build the video URL from the product response
(`https:` + `mediaPrefix` + `sitekey` + `/` + `movie_exported_name` + `.mp4`).
`media/` is git-ignored and absent from worktrees, so use absolute paths.

## Video facts

- One H.264 1920x800 MP4 at 30 fps, fast-start (`moov` index at the front),
  about 1.4 Mbps, publicly readable, supports range requests.
- Fixed composite layout. **Exact rectangles come from Leccap's product API**
  (`info.products[0].movie_exported_video_*` and `..._slides_*`; see
  LECCAP_NOTES.md). For this lecture:
  - **Camera:** x 0, y 0, w 640, h 480
  - **Slides:** x 640, y 0, w 1280, h 800. The 4:3 slide image is
    letterboxed inside, so trim the empty margins or keep them with a
    background that matches.
- **The whiteboard is not in the MP4.** It's a separate image sequence
  (`info.aux_sources`, `kind: writing-surface`): JPEGs (3166x847) with a time
  in seconds each, about one every 3 s, on public S3. Show the image whose time
  is the latest at or before the current playback time. Prefetch a few ahead.
- A saved copy of this lecture's product API response is at
  `~/Documents/lectern/media/har/product.network-response` (JSON). Read the
  rectangles, whiteboard image list, and captions from it for the prototype.
  It is git-ignored; don't commit it or copy URLs from it into git.
- Keep regions in one data structure (normalized 0–1 rectangles) built from
  those fields. A debug view of the full frame with region outlines helps.

## Suggested approach

- One `AVPlayer` with an `AVURLAsset` for the S3 URL.
- Per panel, either:
  - an `AVPlayerLayer` attached to the same player, with `contentsRect` set to
    the panel's region and `videoGravity` keeping the aspect ratio
    (simplest; check that multiple layers on one player decode once and
    stay in sync), or
  - an `AVPlayerItemVideoOutput` feeding one decoded frame per tick into Core
    Image or Metal, drawn into each panel (more control).
- Pick whichever works more cleanly, and note the choice and why.
- Panels show the region at its native aspect ratio. Don't stretch them. The
  camera region is low resolution (640x480), so enlarging it looks soft; that's
  expected.

## Transcript

- For the prototype, use `info.captions` from the saved product API response
  (`{text, intime, outtime}` in seconds). The Leccap Markdown in
  `~/Documents/lecture-transcripts` is a fallback (read only).
- Design the transcript model so Whisper output can replace it later: a list
  of segments with start time, optional end time, and text.
- Highlight the current segment with a periodic time observer, and
  auto-scroll unless the user has scrolled away recently.

## Out of scope

Library, ingest, transcription, offline downloads, VLC export, slide strip,
and polish beyond being pleasant to use. Don't add Google Drive; it was
dropped.

## Done when

- `swift run` (or the `.app` script) opens a window that streams the lecture
  within a few seconds, with working camera and slides panels, resizing,
  toggles, and a clickable synced transcript.
- Seeking anywhere, including from the transcript, keeps all panels in sync.
- A short `docs/PLAYER_NOTES.md` covers how to run it, the rendering approach
  chosen, measured behavior (start time, CPU use while playing, any sync
  issues), the crop rectangles used, and open problems.
- Commit on the agent's branch with no media, URLs, or transcripts in git.
