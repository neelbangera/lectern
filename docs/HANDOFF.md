# Handoff: planning session, 2026-10-31

Context from the first planning session (run from
`lecture-transcripts-extension`). A new session should read this, then
[README.md](../README.md) and [LECCAP_NOTES.md](LECCAP_NOTES.md).

## What the owner wants

A personal Mac app, **Lectern**, that:

1. Stores downloaded University of Michigan Leccap lecture recordings in Google
   Drive.
2. Plays them in its own player. Like Leccap, the camera, slides, and
   whiteboard views are separate panels the viewer can resize and rearrange.
3. Transcribes lectures itself, with better transcripts than Leccap's built-in
   captions.

Related wishes: an "Export for VLC" option, and working with several Claude
sessions in parallel through **T3 Code** (free, open source, uses the existing
Claude subscription, one git worktree per agent).

## Decisions made

- Name and folder: `lectern`, at `~/Documents/lectern`, separate from
  `lecture-transcripts-extension`.
- Lectern is a **Mac app**, not a browser extension. Ingest from Leccap should
  **extend the existing extension** (it already identifies course, term,
  lecture number, and date) rather than build a second extension.
- Player approach: keep Leccap's **single composite MP4** and crop it into
  panels at playback time. Don't split it into separate files; that would cost
  re-encoding time and about three times the storage.
- VLC and IINA are for an **export** (`.mkv` with subtitles and slide
  chapters), not the main player. They can't do synced, resizable panels or a
  clickable transcript.
- Drive access: `drive.file` scope with the Google Picker, which avoids
  Google's restricted-scope security review. OAuth testing mode is fine for one
  user.
- LangChain is not the right tool for this. It's for building apps on the paid
  API, not for orchestrating Claude Code sessions.

## Still undecided (ask the owner)

1. **App framework:** Swift/SwiftUI (native, best video, Mac only) or Tauri
   (web UI, portable). This blocks the player and transcription work.
2. **Transcription:** local and free (MLX Whisper; the benchmark is testing
   this) or a paid cloud API.
3. **Storage:** about 860 MB per 80-minute lecture as delivered, so a semester
   can exceed 100 GB. Options: paid Drive storage, re-encoding to about 720p, or
   keeping audio only (about 48 MB) plus lower-quality video.
4. **Features beyond play and transcribe:** search across lectures, summaries,
   timestamped notes, flashcards?

## Materials still needed from the owner

- **A lecture that uses the whiteboard,** ideally from another course or room,
  to confirm the bottom-left region and whether layouts differ by room.
- **A HAR capture** from Brave DevTools (Network tab) while a lecture plays, to
  find where Leccap's player gets its exact crop rectangles.
- Any known Leccap mishearings (optional). Slides and transcripts are
  already in `~/Documents/lecture-transcripts`.
- Which Google account to use (personal or UMich) and how much Drive storage it
  has.

## Key findings

All details are in [LECCAP_NOTES.md](LECCAP_NOTES.md). In short:

- Each lecture is **one public S3 MP4** (1920x800 H.264 at 30 fps, AAC stereo,
  supports range requests). There's no stream and no sign-in needed (as of
  2026-10-31).
- The MP4 is a **fixed composite** of all views. Viewer settings like "max
  slide size" are applied in the browser and never change the file.
- **Slide-change thumbnails** `t<n>.jpg` exist, but `<n>` is not seconds and
  they are 160x120. Slide text comes from the owner's slide PDFs instead.
- The **recording ID starts with the Unix start time**, which matches the date
  on Leccap's course overview page.

## Transcription benchmark (in progress at handoff)

The full brief, including per-course slide context, is in
[TRANSCRIPTION.md](TRANSCRIPTION.md). Summary:


- Location: `media/benchmark/` (git-ignored; holds media and transcripts).
- Lecture: EECS 484 Fall 2026, lecture 01 "Intro, Almomani", 83 min.
- Files:
  - `audio.m4a`: the audio track, pulled with `ffmpeg -vn -c:a copy`.
  - `leccap.txt`: Leccap's transcript, 1,472 rows, about 10,200 words,
    extracted from the saved player page.
  - `run.sh`: sets up `.venv` with `mlx-whisper` (through `uv`) and runs
    `mlx-community/whisper-large-v3-turbo` twice. `whisper_plain` has no prompt;
    `whisper_prompt` uses an EECS 484 vocabulary prompt. Results go to
    `whisper_*.txt` and `.json`. The script is **safe to rerun** and skips
    finished passes.
  - `compare.py`: word counts, pairwise agreement, course-term counts, and
    side-by-side windows (`python3 compare.py 5 6 10 11`).
  - `log.txt`: progress. A line ending in `done` means both passes finished.
- The run started at 16:05 on an M3 with 24 GB of RAM. It may have stopped when
  the planning session closed. If `log.txt` doesn't end with `done`, run
  `media/benchmark/run.sh > media/benchmark/log.txt 2>&1`.
- There's no human reference transcript. Judge "better" by checking the
  windows from `compare.py` against the audio (`ffplay -ss 300 audio.m4a`),
  focusing on technical terms, names, and repeated or garbled phrases. Leccap
  visibly repeats fragments ("Can I ask you a question? Can I ask you a ...")
  and mishears words.
- Next ideas: priming with slide text from the thumbnails, an LLM cleanup pass
  using the slides as context, and word-level timestamps for click-to-seek.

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

## Suggested parallel tasks (one T3 Code session each)

Start these after the framework decision. Each one needs its own worktree, and
worktrees need at least one commit in the repo.

1. **Ingest (in `lecture-transcripts-extension`):** add the video URL
   (`video#tempvideoid` `src`) and the slide-thumbnail list to the capture
   job, and add a handoff to Lectern. Keep the 1 MB native messaging cap in
   mind.
2. **Player prototype (in `lectern`):** open a local composite MP4, crop the
   camera, slides, and whiteboard into resizable panels driven by one hidden
   decoder, and show a clickable transcript.
3. **Transcription pipeline (in `lectern`):** turn the benchmark into a
   reusable worker that extracts audio, transcribes with vocabulary priming,
   and writes segments with timestamps.
4. **Layout research:** from a HAR capture, find the request with the crop
   rectangles and document it in `LECCAP_NOTES.md`.

## Owner preferences

- Uses **Brave**, never Chrome (see [AGENTS.md](../AGENTS.md)).
- Plans before building. Explain feasibility and tradeoffs, then recommend.
- Media, recording URLs, and transcripts stay out of git.
