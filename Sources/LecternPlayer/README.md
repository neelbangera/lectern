# LecternPlayer

Plays a lecture: video panels, whiteboard, transcript, captions. First built
as the prototype in `docs/PLAYER_PROTOTYPE.md`. Plan: IMPLEMENTATION_PLAN.md
§5.

## Owns

- **One `AVPlayer`** streaming the S3 MP4 (fast-start, range requests).
- **Download while playing:** the player reads through `VideoLoader`, an
  `AVAssetResourceLoader` delegate, instead of streaming the MP4 itself. It
  downloads the file in ranges, 4 at a time, from the playback position on, then
  wraps to the start until the whole file is in `~/Library/Caches/Lectern/videos`
  (named by a hash of the URL). A range the player waits on, after a seek for
  example, starts at once beside the others. One connection to S3 gets only
  about 0.5 MB/s, and unevenly, while 4 get about 1.3 MB/s, the line's limit to
  S3 (2026-11-21), and 2× needs about 0.36 MB/s. That's why AVPlayer's own
  single stream buffered at 2×. A downloaded recording opens from the file. The
  folder keeps up to 6 GB, removing the least recently opened files first.
  Closing the window cancels an unfinished download and deletes its `.part`
  file.
- **Camera and slides panels:** crops of the same video frame, using the
  rectangles from `PlaybackInfo` (never hard-coded). One `AVPlayerLayer` per
  panel on the same player, positioned behind a clipping layer. The notes
  record why.
- **Whiteboard panel:** the separate time-coded JPEG sequence (about one
  every 3 s), showing the latest image at or before the playback time, with
  prefetch and a small cache. Hidden when a recording has none, and by default
  when Leccap's `showWhiteboard` is false.
- **Transcript sidebar:** hidden until opened with the sidebar button or T
  (the choice is saved for every recording). Segments with the current one
  highlighted, click to seek, auto-scroll unless the user recently scrolled,
  and a "temporary" or "final" label. Search (⌘F) lists only matching lines,
  marked in yellow, with an "N of M" count and Previous and Next buttons.
  Return or ⌘G goes to the next match, Shift-Return or ⇧⌘G to the previous,
  and both wrap at the ends. Once the viewer scrolls away from the playing
  line, a "Back to current line" button jumps back. The share menu copies or
  saves the whole transcript as `[4:05] text` lines.
- **Captions:** the current segment's text at the bottom of the big panel,
  hidden in the gaps between segments. The CC button or the C key turns them
  off. The menu beside it sets size, font, bold, color, background, and top or
  bottom; the style and on/off are saved once for every recording.
- **Controls and shortcuts:** play/pause, seek, ±10 s, speed 1×–3× (1, 1.25,
  1.5, 1.75, 2, 2.5, 3), captions (C), transcript (T), search (⌘F), keys 1/2/3
  to toggle panels, and P for the mini player. `<` and `>` step the speed down and up, clamped at the
  ends, and the new speed shows over the video for a second. The speed is saved
  per course, and a recording opens at its course's speed. The single-key
  shortcuts pause while the search field has the cursor. Return and
  Shift-Return step through matches only while it does; ⌘G and ⇧⌘G work
  whenever a search is active.
- **Media keys and Now Playing:** play, pause, play/pause toggle, ±10 s skips,
  and seek from the keyboard media keys, headphones, and Control Center. The
  title, length, position, and rate show in Now Playing; the info updates on
  play, pause, seek, and speed change, not on every tick. The handlers are set
  up when the model is created and removed in `stop()`.
- **Key help and the Playback menu:** `?` shows an overlay listing every key,
  and Esc closes it. The overlay and the app's Playback menu both read one
  list, `KeyHelp.entries` (`KeyHelp.swift`), so a new key goes there and in its
  hidden shortcut button (`P` opens the mini player, from the same list). The menu's items act on the focused player window
  through `PlaybackTarget`, published as a focused scene value, and are disabled
  when that window isn't focused or an action isn't available (for example
  captions with no transcript).
- **Lecture quiz:** the app attaches a `QuizSession` with `attachQuiz`, possibly
  mid-playback. Ordinary playback that crosses an unfinished checkpoint pauses
  and opens the question card (`crossedCheckpoint`: a forward step of at most
  1.5 s, with the quiz on and no question open); every seek clears the
  previous tick until it lands, so a jump (the bar, ±10 s, transcript clicks,
  Skip to start, media keys) passes questions freely. While a question is open,
  play/pause and space can't resume; the way out is the card's buttons or a
  jump, which closes the question without ending it (it opens again if playback
  reaches it) and resumes. Replay This Part seeks to `coversFrom` and plays, leaving the
  checkpoint pending. Q (in `KeyHelp.entries`) turns questions on or off, and
  off closes an open one as skipped. The seek bar marks each checkpoint: an
  orange question mark while it's unfinished and a grey tick once finished,
  with a tooltip listing the times. With questions off there are no marks. The
  marks don't take clicks, which go to the slider. `quizStatus` is the app's
  note, shown as the quiz button's tooltip. Debug builds have `DevelopmentQuizGrader` (eight or
  more words pass) and its `sampleQuiz` for the test lecture.
- **Layout state:** sizes, visibility, which panel is big (saved by the app
  per course).

## Files

| File | What it holds |
| --- | --- |
| `PlayerView.swift` | `PlayerView`: the window's contents, dividers, panels, and captions; the open question's card over the video; the `?` key help overlay; full screen (the controls float over the bottom, fading while the lecture plays and the pointer rests, with bottom captions lifted above them while they show; the window is allowed full screen here, because `windowFullScreenBehavior` in `LecternApp.swift` alone doesn't take, and handles `F`, `⇧F`, and `⌃⌘F` directly at the window); publishes the `PlaybackTarget` for the Playback menu |
| `KeyHelp.swift` | `PlayerAction`, `KeyHelpEntry`, `KeyHelp.entries` (the one key list), `KeyHelpLine` with `KeyHelp.transcriptEntries` (the transcript's j, k, and Return, under their own heading in the overlay; the library's are in `KeyHelp.libraryEntries`, in `LecternApp`), `ListHighlight.moved` (the clamped step for j and k), `PlaybackTarget` (enables and performs each action, the same conditions as the controls), and the `FocusedValues.playbackTarget` key |
| `VideoCache.swift` | `VideoCache`: whole recordings on disk (`cachedFile`, `storedFile` for readers other than the player, the `.part` file, `store`); `byteRanges`; `videosToRemove`, the pure rule that trims the folder to its limit |
| `VideoLoader.swift` | `VideoLoader`, the resource loader the player reads through; `VideoDownload`, the actor that fetches ranges into the `.part` file and answers reads as they arrive; `nextRange`, the pure rule for which range to fetch next |
| `PlayerModel.swift` | `PlayerModel`: the one `AVPlayer`, the clock, controls, volume and mute, the attached quiz and when playback pauses for it, and focus (`frames(in:)` derives a one-panel layout from a copy, so the saved layout never changes); `nextMatch`, the pure rule that picks the next or previous search match and wraps at both ends; `skipToStartTime`, where "Skip to start" jumps (nil when it isn't offered) |
| `NowPlaying.swift` | `NowPlaying`: the remote command handlers (media keys, headphones, Control Center) that send commands to the player, and the Now Playing info; `nowPlayingInfo`, the pure builder for that info |
| `PlayerMemory.swift` | `PlayerMemory`: a course's saved layout, a recording's saved position, the shared caption style, and the shared volume, in UserDefaults |
| `WatchHistory.swift` | `WatchHistory`, `WatchStatus`: saved positions and watched marks; unwatched under 30 s, watched within 5 minutes of the end (half way for clips under 10 minutes) or when marked. The library reads it |
| `CaptionStyle.swift` | `CaptionStyle` (Codable): caption on/off, size, font, bold, color, background, position |
| `PlayerLayout.swift` | `PanelKind`, `PlayerLayout` (Codable, saved by `PlayerMemory`), and the frame math |
| `PanelRegions.swift` | Normalized crop rectangles built from `PlaybackInfo` |
| `CroppedVideoView.swift` | One crop: a full-frame `AVPlayerLayer` inside a clipping layer |
| `MiniPlayer.swift` | `MiniPlayerWindow`: the floating mini player, one panel of the shared video in a small panel above other windows, closed with its player window; `MiniPlayerView`: its contents and bar; `MiniPlayerChoice`: the saved panel (slides or camera, `miniPlayerPanel`) |
| `WhiteboardStore.swift` | Loads, prefetches, and caches the whiteboard images |
| `TranscriptPanel.swift` | Transcript sidebar: search with next and previous match, copy or save, highlighted, auto-scrolling lines (click a time to seek; the text is selectable), and "Back to current line"; j and k move a highlighted line (while the lines have focus, never while the search field does), and Return seeks to it |
| `QuizSession.swift` | `QuizSession`: the open question, draft, graded attempts, grading in flight, reveal, and how each question ends (recorded once through `record`); `crossedCheckpoint`, the pure rule for when playback reaches a checkpoint; `DevelopmentQuizGrader` (debug only) |
| `QuizCard.swift` | `QuizCard`: the question card over the dimmed video: header, question, answer field (⌘Return checks), earlier tries, feedback by verdict, Checking… and errors with Retry, the revealed answer, and Replay This Part, Skip, Show Answer, and Continue |
| `PlayerControls.swift` | Buttons, seek bar (with a mark at each question), speed, the volume popover (`M` mutes), focus (`⇧F`), panel toggles, the mini player (`P`), and questions (`Q`, or a dimmed icon with the app's status before a quiz is attached), full screen (`F` or ⌃⌘F), with their shortcuts; "Skip to start (m:ss)" while it's offered |
| `PlaybackTimeline.swift` | Time lookup, clock text, and `seekBarX` (where a time sits on the seek bar, at the knob's center) |
| `ClassStart.swift` | `classStart(in:)`, where the class proper starts (the first three steady lines after 60 s, repeated filler ignored); `skipToStartTarget`, when "Skip to start" is offered (an unstarted recording, before the class) |

See
[PLAYER_NOTES.md](../../docs/PLAYER_NOTES.md) for measurements and open problems.

## Doesn't own

Fetching `PlaybackInfo` or transcripts. It receives them from the app.

## Notes

The camera crop is only 640×480, so enlarging it looks soft. That's
expected. The slides crop is 1280×800 with a letterboxed 4:3 slide inside.

The "Temporary" or "Final" label comes from the `transcriptState` the app passes
to `PlayerModel`. Without it, there's no label. `replaceTranscript(_:state:)` swaps
in a new transcript and label while playing, keeps the position, and picks the line
at that time again; the app uses it when a temporary transcript becomes final. Debug builds print AVPlayer's
reason for each rate change, which is how the stops in PLAYER_NOTES.md are
traced.

The layout is saved per course, and every recording of that course opens with
it. The position is saved per recording, when playback pauses or the window
closes, and is applied once the video is ready. A saved layout wins over
Leccap's whiteboard default. Without one, the whiteboard starts hidden when
`showWhiteboard` is false, and shown otherwise.
