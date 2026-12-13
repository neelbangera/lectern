# Player notes (T-11)

Measured on 2026-11-02 on the owner's Mac (Apple M3, macOS 15.7), over the home
network, with a debug build and EECS 484 lecture 01. The owner's check by eye
is still to come; see [Not yet checked](#not-yet-checked).

## How to run it

The test lecture lives in the ignored `media/dev/lecture.json`, which holds the
title, the video URL, and the path of the saved product response. Never commit
that file or the URL. The brief's format is in
[PLAYER_PROTOTYPE.md](PLAYER_PROTOTYPE.md).

```sh
tools/run-dev.sh
```

Then choose **Dev > Open Test Lecture**, or open any fake recording. This route
uses stub sign-ins, so it never touches the saved sign-ins.

`tools/build-app.sh debug && open build/Lectern.app` also works, with the real
environment. Each rebuild has a new ad hoc signature, so macOS may ask again
for the Documents folder (the test lecture).

Real recordings play from the library, in debug and release builds alike. Only
**Dev > Open Test Lecture** plays the ignored test lecture.

Shortcuts: space (play or pause), left and right arrows (10 s), 1, 2, 3 (toggle
camera, slides, whiteboard). Double-click a panel, or use the button that
appears on hover, to make it big.

To repeat the measurements, run the built binary directly with
`LECTERN_DEV_PLAYER_CHECK=1` and `LECTERN_DEV_HOME=<temporary folder>`. It plays
muted in a floating window for about 2 minutes, writes `[player]` lines to
standard error, and quits. `LECTERN_DEV_PLAYER_CHECK=soak` plays for 10 minutes
instead, toggling a panel every 15 s. `LECTERN_DEV_PLAYER_CHECK=cache` plays at
2× until the whole file has downloaded and playback moves to it. Don't print other standard error output
or error details, since they can hold the URL.

## Rendering approach

**One `AVPlayer`, with one `AVPlayerLayer` per video panel.** Each layer is the
full 1920x800 frame, with `.resize` gravity, sized and offset inside a smaller
`masksToBounds` layer so only the panel's crop shows
(`CroppedVideoNSView.placement`).

- **Why:** it needs no per-frame code, and all layers share one player clock,
  so the panels can't drift. `AVPlayerItemVideoOutput` with Core Image or Metal
  would have meant drawing every frame ourselves.
- **Not `contentsRect`:** the plan's suggestion wasn't tried. Clipping uses only
  ordinary layer geometry and worked the first time.
- **Two layers on one player both show video on macOS.** Window screenshots
  confirmed this, including after a swap and after hiding and reshowing panels.
- **It decodes once:** the system decoder used the same CPU with one video
  layer as with two (see below).

Panels sit in one `ZStack` at frames from `PlayerLayout.frames`, a pure,
tested function, rather than in `HSplitView`. The dividers are custom, so their
positions are plain numbers in a `Codable` struct, which T-29 saves per course.

## Measurements

Six timed runs, the last on the final code.

| Measure | Result |
| --- | --- |
| Open to first frame | 1.8–2.5 s |
| Open to playing | 2.4–3.1 s |
| Seek, press to playing again | 0.2–1.2 s, usually about 0.5 s |
| Seek accuracy | Landed on the exact target every time |
| 2× playback | 39.9 s of video in 20 s |
| Stalls and stream errors | 0 |
| App memory | about 240 MB |
| Download | **470–585 MB in the first minutes; see open problems** |

CPU while playing at 1×, as a percentage of one core, 20 s per step, final run:

| Panels | Lectern | Video decoder | WindowServer |
| --- | --- | --- | --- |
| All three | 13.6–20.1 | 2.3–2.4 | 26–27 |
| Slides only | 16.6 | 2.5 | 19 |
| Camera and slides | 13.7 | 2.6 | 18 |
| All three, 2× | 17.3 | 3.0 | 40 |

The decoder's figure is what shows there's one decode. WindowServer's load is
noisy and includes everything else on screen, and Lectern's includes the debug
build's overhead. The first step of each run reads high because it follows the
seeks and the initial download.

## Sync

**Between camera and slides:** they're crops of one decoded frame on one clock,
so there's nothing to drift. At 11:26 all three panels showed the same slide,
including the slide visible on the projector in the camera crop.

**Whiteboard:** it shows the last image at or before the playback time, so it
can lag by up to its roughly 3 s interval. That's how the data is made. No
frame-accurate measurement was made of any of this.

Each seek changes the transcript and whiteboard at once, before the video lands.

## Crop rectangles

These come from the product data, never from code. For this lecture, on a
1920x800 frame:

| Panel | Pixels (x, y, w, h) | Normalized |
| --- | --- | --- |
| Camera | 0, 0, 640, 480 | 0, 0, 0.333, 0.6 |
| Slides | 640, 0, 1280, 800 | 0.333, 0, 0.667, 1 |

The slide margins inside the slides crop are black in the video and match the
panel's background, so they're kept rather than trimmed. The whiteboard isn't in
the video.

## Problems found and fixed

- **`parseProduct` couldn't read a real response.** Leccap sends the
  `movie_exported_*` numbers as strings, and the fixture uses numbers. It now
  accepts both. T-17 and T-25 would have hit the same failure.
- **Real captions hold literal `<br />` tags,** in 681 of 1,473 captions. The
  parser now turns them into spaces, for everything downstream.

Both changes are outside the card's Touch list, as are the player's tests.
`LecternPlayer` has no test target, and adding one means editing
`Package.swift`, so they're in `Tests/LecternAppTests/PlayerLogicTests.swift`.

## Open problems

- **Buffering at 2× (fixed 2026-11-21).** One connection to S3 gets about
  0.5 MB/s, unevenly (0.12–0.5 MB/s seen), and 2× needs about 0.36 MB/s.
  Several connections together reach about 1.3 MB/s, the line's limit to S3;
  4 and 16 gave the same. The player now reads through `VideoLoader`, which
  downloads 4 ranges at a time from the playback position and keeps the whole
  file in the cache, so AVPlayer's own read-ahead (about 470 MB in the first
  minute) is gone too. With 500 KB ranges, the `cache` check at 3× showed the
  first frame after 2.8 s (1 MB ranges: 7.5 s), waited 1.75 s in its first 30 s,
  and played again 0.48 s after a seek to the middle (before a waited range
  was fetched at once: about 22 s). The whole 862 MB file took 13.4 minutes
  (`manualWholeVideoDownload`, `LECTERN_MANUAL_VIDEO=1`).
- **Playback stopped by itself in 3 of 7 finished runs.** Two show only as CPU
  falling away. The third, a 10-minute soak with diagnostics, went to paused
  with no stall, no error, and 40 minutes buffered, so it wasn't the network. The
  system log shows `bluetoothd` forwarding Play and Pause commands from the
  owner's headphones to Brave in the same few seconds, and such commands also
  cluster around one of the other two. That points to the headphones, but the log
  doesn't show a command reaching Lectern, so the cause isn't proven. The app
  shows Paused and resumes normally. If it happens with no headphone press, the
  debug build logs the reason for each rate change (`AVPlayer.rateDidChangeNotification`,
  T-30). That log hasn't been checked against a real stop yet.
- **The player doesn't handle a dropped connection specially.** A stream that
  fails before starting shows an error, but a failure in mid-playback hasn't been
  tested.
- **Not built:** the captions overlay. The "temporary" or "final" label is in
  (T-30), and the layout per course and the playback position per lecture are
  saved (T-29).
- **Whiteboard:** `PlaybackInfo` carries Leccap's `info.showWhiteboard` (T-30).
  It was false for this lecture when measured, so the whiteboard now starts
  hidden for lectures like it. The panel's images download only while it's
  visible.

## Not yet checked

Nobody has checked these by hand, because they need a person at the window:
dragging all three dividers, the keyboard shortcuts, the hover button,
double-click to make big, clicking a transcript line, sound, speed changes from
the menu, and auto-scroll pausing after a manual scroll. The panel toggles and
swaps were driven from code, not from clicks.

The rate-change log (T-30) also needs a real stop to check against. It's manual
check 8 in [ORCHESTRATION.md](ORCHESTRATION.md).

Headphone and media-key commands now reach Lectern on purpose (T-39). While a
player is open, Lectern handles Play, Pause, play/pause, the 10-second skips, and
seek from the headphones, the keyboard media keys, and Control Center, and it
removes those handlers when the window closes. So a headphone press can now pause
or resume the lecture, which changes what check 8 has to rule out. Note whether a
headphone button was pressed just before any stop. A stop right after a press may
be that command rather than a fault, so read the rate-change reason in the debug
log before deciding which it was.
