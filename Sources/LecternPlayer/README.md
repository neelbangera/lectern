# LecternPlayer

Plays a lecture: video panels, whiteboard, transcript, captions. First built
as the prototype in `docs/PLAYER_PROTOTYPE.md`. Plan: IMPLEMENTATION_PLAN.md
§5.

## Owns

- **One `AVPlayer`** streaming the S3 MP4 (fast-start, range requests).
- **Camera and slides panels:** crops of the same video frame, using the
  rectangles from `PlaybackInfo` (never hard-coded). Preferred: one
  `AVPlayerLayer` per panel with `contentsRect`. Alternative: video output
  into Core Image or Metal. The prototype picks one and records why.
- **Whiteboard panel:** the separate time-coded JPEG sequence (about one
  every 3 s), showing the latest image at or before the playback time, with
  prefetch and a small cache. Hidden when a recording has none.
- **Transcript view:** segments with the current one highlighted, click to
  seek, auto-scroll unless the user recently scrolled, and a "temporary" or
  "final" label.
- **Captions overlay** from the same segments.
- **Controls and shortcuts:** play/pause, seek, ±10 s, speed 1×–2×, keys
  1/2/3 to toggle panels.
- **Layout state:** sizes, visibility, which panel is big (saved by the app
  per course).

## Doesn't own

Fetching `PlaybackInfo` or transcripts. It receives them from the app.

## Notes

The camera crop is only 640×480, so enlarging it looks soft. That's
expected. The slides crop is 1280×800 with a letterboxed 4:3 slide inside.
