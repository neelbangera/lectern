# LecternPlayer

Plays a lecture: video panels, whiteboard, transcript, captions. First built
as the prototype in `docs/PLAYER_PROTOTYPE.md`. Plan: IMPLEMENTATION_PLAN.md
§5.

## Owns

- **One `AVPlayer`** streaming the S3 MP4 (fast-start, range requests).
- **Camera and slides panels:** crops of the same video frame, using the
  rectangles from `PlaybackInfo` (never hard-coded). One `AVPlayerLayer` per
  panel on the same player, positioned behind a clipping layer. The notes
  record why.
- **Whiteboard panel:** the separate time-coded JPEG sequence (about one
  every 3 s), showing the latest image at or before the playback time, with
  prefetch and a small cache. Hidden when a recording has none, and by default
  when Leccap's `showWhiteboard` is false.
- **Transcript view:** segments with the current one highlighted, click to
  seek, auto-scroll unless the user recently scrolled, and a "temporary" or
  "final" label.
- **Captions overlay** from the same segments (not built yet).
- **Controls and shortcuts:** play/pause, seek, ±10 s, speed 1×–2×, keys
  1/2/3 to toggle panels.
- **Layout state:** sizes, visibility, which panel is big (saved by the app
  per course).

## Files

| File | What it holds |
| --- | --- |
| `PlayerView.swift` | `PlayerView`: the window's contents, dividers, and panels |
| `PlayerModel.swift` | `PlayerModel`: the one `AVPlayer`, the clock, controls |
| `PlayerMemory.swift` | `PlayerMemory`: a course's saved layout and a recording's saved position, in UserDefaults |
| `PlayerLayout.swift` | `PanelKind`, `PlayerLayout` (Codable, saved by `PlayerMemory`), and the frame math |
| `PanelRegions.swift` | Normalized crop rectangles built from `PlaybackInfo` |
| `CroppedVideoView.swift` | One crop: a full-frame `AVPlayerLayer` inside a clipping layer |
| `WhiteboardStore.swift` | Loads, prefetches, and caches the whiteboard images |
| `TranscriptPanel.swift` | Highlighted, clickable, auto-scrolling transcript |
| `PlayerControls.swift` | Buttons, seek bar, speed, and panel toggles, with their shortcuts |
| `PlaybackTimeline.swift` | Time lookup and clock text |

Not built yet: the captions overlay. See
[PLAYER_NOTES.md](../../docs/PLAYER_NOTES.md) for measurements and open problems.

## Doesn't own

Fetching `PlaybackInfo` or transcripts. It receives them from the app.

## Notes

The camera crop is only 640×480, so enlarging it looks soft. That's
expected. The slides crop is 1280×800 with a letterboxed 4:3 slide inside.

The "Temporary" or "Final" label comes from the `transcriptState` the app passes
to `PlayerModel`. Without it, there's no label. Debug builds print AVPlayer's
reason for each rate change, which is how the stops in PLAYER_NOTES.md are
traced.

The layout is saved per course, and every recording of that course opens with
it. The position is saved per recording, when playback pauses or the window
closes, and is applied once the video is ready. A saved layout wins over
Leccap's whiteboard default. Without one, the whiteboard starts hidden when
`showWhiteboard` is false, and shown otherwise.
