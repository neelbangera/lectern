# LecternCore / Slides

Reads instructor slide deck file names into lecture numbers and standard
stems. Pure string rules, no files. Plan: IMPLEMENTATION_PLAN.md §8.

## Holds

- `SlideDeckName` (`SlideDeckName.swift`): `lec07-lec8-SQL.pdf` → lectures 7…8, stem `07-08-sql`.
  `LecternSlides` calls it during sync.

## Rules

- `lecNN` starts a lecture deck. A second `lecNN` or bare number after it
  extends the range, if it isn't smaller.
- A leading number (`01-…`, `05.5-…`) is a discussion deck. Anything else
  covers no lecture.
- A topic counts as an abbreviation when no run of letters in it is five or
  more long (`RA`, `ER2reln`). Only then does the slide title replace it.
- Stems are lowercase ASCII with hyphens. Numbers have two digits; a
  discussion decimal stays (`05.5-midterm-review`).
