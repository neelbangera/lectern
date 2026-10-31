# Leccap media notes

Observed on 2026-10-31 from EECS 484 Fall 2026, lecture "01 Intro, Almomani",
using the saved player pages in `lecture-transcripts-extension` (`open.html`,
`closed.html`) and the media file itself. One lecture only; confirm on other
courses and rooms before relying on any of this.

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
- Size: 862,830,153 bytes for 4979.7 s (83 min), about 10 MB per minute.
- Audio only (`ffmpeg -vn -c:a copy`): 48 MB.

## One file, all views

The MP4 is a fixed composite of every view. The player's Video, Slides, and
Whiteboard sizes are applied in the browser by cropping regions onto canvases,
so user settings never change the stored file. The layout was identical at
10:00 and 60:00.

Approximate regions, estimated from frames, not from Leccap's data:

| View | Region (x, y, w, h) | Notes |
| --- | --- | --- |
| Camera | 0, 0, 640, 480 | Instructor camera |
| Slides | ~746, 0, ~1067, 800 | 4:3, native size of the slides |
| Whiteboard | bottom-left, below camera | Black in this lecture (Whiteboard was off); unverified |

The exact crop rectangles probably come from a request the player makes. A HAR
capture from Brave DevTools while a lecture plays should reveal them.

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

- **`<n>` is not seconds.** `t1213` shows the idle projector screen that
  appears at about 4850 s, near the end of the 4980 s lecture. A factor of
  about 4 fits the end but did not match exactly at `t142`. Unresolved.
- Thumbnails are 160x120, too small for OCR. Use the owner's slide PDFs for
  slide text, and video frames (slides region) if per-slide timing is needed.

## Personal use

These are personal study copies. Do not commit media, media URLs for specific
recordings, or transcripts to a public repository, and do not share them.
