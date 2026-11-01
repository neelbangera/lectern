# Transcription plan and benchmark brief

Goal: transcripts that are clearly better than Leccap's, especially on
course-specific words (technical terms, acronyms, names, code and SQL
identifiers) that generic speech recognition mishears.

## Decision (owner, 2026-10-31)

**Use Leccap's own transcript plus free local fixes. No transcription model
for now, and no Claude or other cloud calls from scripts.**

- **Source:** Leccap's captions, from the product API (`info.captions`) or the
  `lecture-transcripts` repository. **Leccap posts them a few hours after the
  lecture**, so a fresh recording has no transcript at first.
- **Fixes** (`transcription/fix_transcript.py`, free, a few seconds per
  lecture):
  1. **Repeat filter:** collapses Leccap's loops ("Can I ask you a question?"
     many times, "Okay." eight times). A phrase of 3+ words repeated 3+ times
     in a row, or 1–2 words repeated 5+ times, becomes one copy. It also
     collapses real stutters ("and, and, and" → "and"), and doesn't remove
     break chatter that doesn't repeat.
  2. **Vocabulary check:** corrects near-misses of course terms from the
     slides ("MangoDB" → "MongoDB", "Rydal Momani" → "Raed Almomani"), with
     guards against changing ordinary words. Vocabulary comes from
     `transcription/context.py`, built from the slide PDFs.
  3. **Hand corrections:** recurring errors go in
     `media/courses/<course>/context/corrections.tsv` (heard, tab, correct),
     applied to every lecture.
- Output: `media/courses/<course>/transcripts/<NNN>.md` (same `[mm:ss]`
  format) plus `<NNN>.changes.txt` listing every change.
  Run: `uv run transcription/fix_transcript.py eecs484 1`.
- **Known limits:** errors every source shares ("table" for "tuple", "an order"
  for "unordered", "ACS 484" for "EECS 484") stay unless added to
  `corrections.tsv`.

**Before Leccap's transcript arrives (decided): a temporary Parakeet
transcript.**
- When a new recording is found, Lectern downloads its audio and runs
  **Parakeet TDT v2** (`parakeet-mlx`) locally: free, about 2 minutes per
  lecture, no network or Claude calls. The same free fixes run on its output.
- The transcript panel and captions show it right away, labeled as
  temporary.
- When Leccap's captions become ready (`captionStatus: ready` in the product
  API), Lectern cleans them with the free fixes and **replaces** the
  temporary transcript. The Parakeet version can be discarded.
- Only recordings the owner follows get this (not hidden discussion sections
  or junk recordings).

Parakeet v2 is also the fallback if a lecture never gets a Leccap transcript,
if word-level timing for click-to-seek becomes important (Leccap times lines,
not words), or if Leccap proves worse for other lecturers or rooms.

### Benchmark summary (partial; see `media/benchmark/`)

- Stopped early by the owner. Finished on 7 windows: Parakeet v2 and v3, MLX
  Whisper turbo, large-v3, and distil; Qwen3 partly. Not run: whisper.cpp
  (partly), Granite, faster-whisper, WhisperX, chunked prompting, and the
  full-lecture runs. Skipped: Cohere (license not accepted), Apple's
  recognizer (Dictation off). `docs/BENCHMARK_RESULTS.md` was not written.
- **Caveat:** the reference transcripts were assembled from the engines' own
  outputs (no one listened to the audio), so error-rate differences under
  about 1% are noise.
- On these windows, Leccap was about as accurate as the best local model on
  everyday speech (roughly 1.2% vs 0.8–1.3% for Parakeet v2). Leccap's real
  weaknesses were course terms and break-time loops, which the free fixes
  address. Parakeet v2 was the best and fastest local model (about 40x
  real time, little break-time junk).
- LLM cleanup: local Gemma 12B was slow and harmful. Claude Haiku sometimes
  fixed shared errors ("tuple", "EECS 484") but inconsistently between runs,
  and made some bad edits ("give it a name" → "give it a schema"). Dropped.

Core idea: **store context for each course**, built from the lecture slide
PDFs, and use it to prime and correct transcription.

## Read first: practical notes

- **`media/` is git-ignored, so T3 Code worktrees won't contain it.** Always
  use absolute paths under `~/Documents/lectern/media/`.
- Media, slides, and transcripts never go into Lectern's git (see
  `AGENTS.md`). Slides and Leccap transcripts are read from
  `~/Documents/lecture-transcripts` (see below).
- Machine: Apple M3 with 24 GB of RAM. `ffmpeg`, `tesseract`, and `uv` are
  installed. No PDF text tool is installed yet; install one into the
  benchmark venv (`pypdf` or `pymupdf`) rather than system-wide.
- Never commit recording URLs.

## Source material: `~/Documents/lecture-transcripts`

The owner's private GitHub repository `neelbangera/lecture-transcripts`,
cloned to `~/Documents/lecture-transcripts`, is the **source of truth for
slides and Leccap transcripts**. Read from it; don't copy its files into
Lectern.

- **Read only.** The extension publishes new transcripts to it (write-once),
  and `scripts/drive_sync.py` syncs slides into it from Google Drive. Lectern
  agents must never commit, push, or edit files there. Run `git pull` in it
  first to get the latest material.
- Layout (course slug folders, no term level):

  ```text
  <course>/NNN.md                 Leccap transcript, plain
  <course>/timestamped/NNN.md     Leccap transcript, [mm:ss] lines
  <course>/discussions/...        same, for discussion sections
  <course>/slides/NNN-topic.pdf   lecture decks
  <course>/slides/discussions/    discussion decks
  ```

- **Decks can cover several lectures.** The file name prefix is a lecture
  number or a range: `002-003-er-model.pdf` covers lectures 2 and 3. There are
  also extra decks like `midterm-review.pdf`. Lecture numbers in transcript
  file names (`001.md`) match these prefixes.
- Snapshot on 2026-10-31: `eecs484` has transcripts 001–012 and 014, plus 12
  lecture decks (001 through 015) and 6 discussion decks. `eecs491` also has
  `notes/` and `readings/`, which are useful vocabulary sources too.
- The Leccap transcripts are the **baseline** for every lecture, not only
  lecture 01. `eecs484/timestamped/001.md` matches the benchmark's
  `leccap.txt`.

## Per-course context store

Generated context lives in Lectern's ignored `media/` folder, keyed to the
source repository's course slugs:

```text
~/Documents/lectern/media/courses/<course>/context/
  glossary.txt       course-wide terms and phrases, one per line, ranked
  lectures/<NNN>.txt terms for one lecture (from the deck that covers it)
  names.txt          instructor, TAs, people and products named in class
  corrections.tsv    known mishearings -> correct form (e.g. "sequel" -> "SQL"
                     only where it is clearly the language), added over time
```

Example: `media/courses/eecs484/context/`. Slides are read from
`~/Documents/lecture-transcripts/<course>/slides/`, never copied.

Building the glossary from slides:

1. Extract text per page from each PDF.
2. Keep distinctive terms: words and 2–4 word phrases that are rare in
   everyday English but frequent in the deck (compare against a general word
   frequency list), plus all acronyms, capitalized names, and code-like
   tokens (`snake_case`, `CamelCase`, SQL keywords, `B+`).
3. Rank by frequency across the course. Keep the files plain text so the owner
   can edit them.
4. Map each lecture number to the deck whose prefix or range covers it, so
   per-lecture terms are available.

## How to use the context (and Whisper's limits)

- Whisper's prompt holds at most about 224 tokens, and `initial_prompt` mainly
  affects the first 30-second window. After that, Whisper conditions on its
  own previous output. **One prompt for a whole 83-minute lecture fades
  quickly**, so a course-wide glossary can't fit or stay in effect.
- So the options to test, roughly cheapest first:
  1. **Lecture-deck prompt:** the top terms from that lecture's own deck only.
  2. **Chunked prompting:** split the audio into chunks of about 2–5 minutes at
     silences, and give each chunk a prompt of the relevant terms, starting
     from the lecture deck. Later, if slide timing is known, use the terms of
     the slides on screen during that chunk.
  3. **Glossary correction pass:** fuzzy-match the transcript against the
     glossary and `corrections.tsv` and fix near-misses. Cheap, but can
     over-correct.
  4. **LLM cleanup pass:** a model rewrites each segment with the glossary and
     the slide text as context, told to fix only mis-recognized words, keep
     the wording and timestamps, and not summarize.
- Slide timing is not solved. Leccap's thumbnail names (`t<n>.jpg`) are **not
  seconds** (`t1213` matches about 4850 s; a ×4 factor fits the end of the
  lecture but not exactly elsewhere), and the thumbnails are only 160×120. If
  per-slide timing becomes important, match video frames (slides region) to
  PDF pages instead.

## Benchmark

Lecture: EECS 484 Fall 2026, lecture 01 "Intro, Almomani" (83 min). Files are
in `~/Documents/lectern/media/benchmark/`:

- `audio.m4a`: the audio track (48 MB).
- `leccap.txt`: Leccap's transcript (1,472 rows, about 10,200 words).
- `run.sh`: sets up `.venv` with `mlx-whisper` and runs
  `whisper-large-v3-turbo` plain, then with a hand-written EECS 484 prompt.
  Safe to rerun; skips finished passes. **Neither pass finished yet.**
- `compare.py`: word counts, agreement between sources, course-term counts,
  and side-by-side windows.

### Engines to compare (all free)

The goal is a broad comparison, not just Whisper. Engines differ in accuracy,
speed on Apple silicon, timestamps, and above all **whether they can take
course vocabulary**. The model landscape moves fast, so check the current
Hugging Face Open ASR Leaderboard before starting and add any strong new open
model. Skip anything that won't run on this Mac after a reasonable attempt,
and say so in the results.

Local (free, private; preferred):

| Engine | Why include it | Vocabulary support |
| --- | --- | --- |
| MLX Whisper: `large-v3`, `large-v3-turbo`, `distil-large-v3` | Native Apple silicon; the baseline family | `initial_prompt` (about 224 tokens, fades) |
| whisper.cpp (Metal / Core ML) | Same models, different speed and decoding | `--prompt` |
| faster-whisper | Has a `hotwords` option built for this use | `hotwords` + `initial_prompt` (CPU only on Mac, so slower) |
| WhisperX | Word-level timestamps (click-to-seek) and speaker labels | Inherits faster-whisper |
| NVIDIA Parakeet TDT (`parakeet-mlx`) | Among the most accurate open English models, and fast | None built in, so test with the correction passes |
| Open audio-LLMs (e.g. Voxtral, Granite Speech), if they run locally | Can take the glossary as plain-text instructions | Text instructions |
| Apple on-device speech (`SFSpeechRecognizer`, on-device mode) | Built into macOS, no model download | `contextualStrings` (custom vocabulary list) |

Free cloud tiers (optional, second priority): Groq (hosted Whisper), Gemini
(long audio, can take the glossary in the prompt), and the sign-up credits from
Deepgram or AssemblyAI. These upload lecture audio to a third party, so **ask
the owner before sending anything**, and only send the benchmark windows.
Check the current free limits; don't assume them.

### Two-stage plan (to keep run time sane)

Each full lecture is 83 minutes, so don't run everything on all of it.

1. **Screening:** run every engine on the three reference windows only, with
   about 30 s of extra audio on each side so models have context. Cut them with
   `ffmpeg -ss <start> -t <len> -i audio.m4a`. For each engine, test three
   settings: no context, its own vocabulary feature (if any) fed from the
   lecture-deck terms, and the glossary correction pass on its output.
2. **Finalists:** run the best two or three combinations on the full lecture.
   Add the chunked-prompt approach and the LLM cleanup pass. Measure full
   run time, and spot-check the parts of the lecture outside the windows.

Always include Leccap's transcript as the baseline. The partly built
`run.sh` (MLX Whisper turbo, plain and hand-written prompt) can be reused or
replaced.

### Measuring "better"

There is no reference transcript, so make one.

1. Pick three 3-minute windows (suggested: 5:00–8:00, 30:00–33:00,
   60:00–63:00). Write a careful reference transcript for each by listening
   (`ffplay -ss 300 -t 180 audio.m4a`), with the slides at hand. Mark anything
   uncertain. The owner may want to check these.
2. Report **word error rate** per variant on those windows (`jiwer`, after
   lowercasing and removing punctuation).
3. Report **term accuracy**: of the glossary terms said in the reference
   windows, how many each variant got right. This is the metric that matters
   most for this project.
4. Record run time per variant (as a multiple of real time), peak memory, and
   whether it gives word-level timestamps. Show a few example lines where
   variants differ.

Write results to `docs/BENCHMARK_RESULTS.md` (a table of engine × setting
with error rate, term accuracy, speed, and notes; short excerpts only, no full
transcripts) and recommend a pipeline. Keep each engine's setup in its own
script under `~/Documents/lectern/media/benchmark/` so runs can be repeated
on other lectures.

## Inputs needed from the owner

- Nothing required: slides and Leccap transcripts are in
  `~/Documents/lecture-transcripts`.
- Optionally: known mishearings from Leccap transcripts, for
  `corrections.tsv`.
