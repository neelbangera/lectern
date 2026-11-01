# Course library and its GitHub mirror

Owner requirement (2026-10-31): **Lectern stores all the files for each class,
organized better than today, and the whole library also lives in a GitHub
repository so AI chats (for example claude.ai with GitHub connected) can pull
it in as context.**

Lectern is the single writer of the new library repository. The old
`lecture-transcripts` repository (fed by the extension and the slide sync) is
archived after migration.

## What goes where

| Item | On the Mac (Lectern library) | In the GitHub repo |
| --- | --- | --- |
| Cleaned transcript (final, from Leccap) | yes | **yes** |
| Temporary Parakeet transcript | yes | no (replaced locally) |
| Leccap's raw transcript | yes | no (the cleaned one plus its change log is enough) |
| Slide PDFs | yes | **yes** |
| Slide text as Markdown (extracted per page) | yes | **yes**, since AI chats read text far better than PDFs |
| Readings and notes | yes | **yes** |
| Lecture metadata (date, topic, section, length) | yes | **yes**, as front matter and course indexes |
| Course vocabulary (`context/`) | yes | yes (small, useful context) |
| Compressed audio | yes | no (too big for git) |
| Video | streamed, optional download | no |

The repository stays **private**. It holds course material and recordings'
words, which are for personal study only.

## Proposed repository layout

Organized by term, then course, so later semesters don't collide:

```text
README.md                         generated: terms and courses, links
fall-2026/
  eecs484/
    README.md                     generated: course index, every lecture with
                                  date, topic, and links to transcript and slides
    lectures/
      05-mapping-er-to-relational.md
    discussions/
      012/
        01-er-diagrams.md         only the owner's chosen section
    slides/
      05-er-to-relational.pdf
      05-er-to-relational.md      slide text, "## Slide N" per page
      07-08-sql.pdf               decks covering two lectures keep the range
      midterm-review.pdf
    readings/
    notes/
    context/
      glossary.txt
      corrections.tsv
```

Each lecture file is self-contained for an AI reader:

```markdown
---
course: EECS 484
term: Fall 2026
kind: lecture
number: 5
topic: Mapping ER to Relational
date: 2026-09-15
instructor: Almomani
duration: "1:22:58"
slides: ../slides/05-er-to-relational.pdf
slide_text: ../slides/05-er-to-relational.md
transcript_source: leccap + lectern fixes
---

# EECS 484 · Lecture 05 · Mapping ER to Relational

## Transcript

[00:00] ...
```

- One transcript per lecture, with timestamps in `[mm:ss]` lines (they help
  an AI answer "when did they cover X"). No separate plain and timestamped
  copies.
- Names match Lectern's standard naming (see LIBRARY_AND_INGEST.md).
- Generated `README.md` indexes let an AI find the right file quickly.

## Syncing

- Lectern keeps its library as a local git checkout and commits and pushes
  after changes: a new final transcript, new slides, an edit. Commit messages
  name what changed (for example `Add EECS 484 lecture 15 transcript`).
- Temporary Parakeet transcripts are never pushed. A lecture appears in the
  repo once Leccap's cleaned transcript exists.
- GitHub access: reuse the extension's approach (a GitHub App with device-flow
  sign-in, token in the Keychain) or a fine-grained token limited to this one
  repository.
- Slides arrive in Lectern first (from Drive or the existing sync, still to
  decide), then get pushed with their extracted text.

## Decisions (owner, 2026-10-31)

- **New private repository `lectern-library`** for the library (GitHub,
  owner's account; local checkout at `~/Documents/lectern-library`). `lecture-transcripts` gets archived after migration.
- **Discussions: only the chosen section** goes into the repository.

## Migration from `lecture-transcripts`

- Existing content: EECS 484 and EECS 491 transcripts (plain and timestamped),
  slides, discussion slides, and EECS 491 readings and notes, about 37 MB.
- Plan: Lectern imports it once into the new repository's layout (renaming
  files to the standard names, merging plain and timestamped transcripts into
  one file with front matter, adding slide text), then `lecture-transcripts`
  is archived (read only on GitHub, history kept).
- Until then, `~/Documents/lecture-transcripts` stays read only for Lectern
  agents (see AGENTS.md).
