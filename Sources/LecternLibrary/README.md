# LecternLibrary

Stores everything: app state locally, and course content in the
`lectern-library` git repository. Plan: IMPLEMENTATION_PLAN.md §9; layout:
`docs/COURSE_REPO.md`.

## Owns

- **Local database** at `~/Library/Application Support/Lectern/lectern.sqlite`:
  courses, recordings, playback-info cache, job queue, settings (discussion
  choice, slide folders), owner renames. Schema migrations. See
  [Database/](Database/README.md).
- **Local files** under `~/Library/Application Support/Lectern/`:
  disposable audio, temporary transcripts, whiteboard image cache, logs (no
  transcript text or tokens).
- **Content store:** user-configured private checkout (for example
  `~/Documents/lectern-library`, mirroring a private `<owner>/lectern-library`
  repository):
  - `<term>/<course>/lectures/NN-topic.md`: front matter (course, term,
    kind, number, topic, date, instructor, duration, slides, slide_text,
    transcript_source) + `## Transcript` with `[mm:ss]` lines
  - `<term>/<course>/discussions/<section>/NN-topic.md`
  - `<term>/<course>/slides/NN-topic.pdf` and `.md`
  - `<term>/<course>/readings/`, `notes/`, `context/`
  - generated `README.md` indexes per course and at the root (text written by
    [Files/](Files/README.md), which does no I/O)
- **Publishing:** write files, commit with a clear message, push via
  `/usr/bin/git` using the owner's existing GitHub credentials (fallback: a
  fine-grained token in the Keychain). Batched, debounced, and retried when
  offline. Renames use `git mv` and update indexes. See
  [Publishing/](Publishing/README.md).
- **Migration** (one time): import `~/Documents/lecture-transcripts` (read
  only) into the new layout. See [Migration/](Migration/README.md).

## Rules

- Only final transcripts and the chosen discussion section are published.
- From a course's `context/` folder, only `glossary.txt` and `corrections.tsv`
  are published. `names.txt` and `lectures/` stay on the Mac.
- Never publish audio, video, temporary transcripts, or anything outside the
  library layout.
