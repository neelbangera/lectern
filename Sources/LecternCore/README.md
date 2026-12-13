# LecternCore

Plain models and rules shared by every target. **No I/O:** no networking,
files, database, or UI. Everything here is pure and unit tested. Plan:
IMPLEMENTATION_PLAN.md §3.

## Owns

- **Models** in [Models/](Models/): `Course`, `Recording`, `PlaybackInfo` (MP4,
  panel rectangles, slide times, whiteboard images and whether Leccap shows
  them by default, captions),
  `TranscriptSegment`, `SlideDeck`, `DiscussionChoice` (all, none, or a
  section), settings values. Data only, see its README.
- **Naming rules** in [Naming/](Naming/) (ported from the extension's `identity-derivation.ts`):
  - kind and section from `fileUnder` (`Lecture - 001`, `Discussion - 021`,
    or `DEMO 402 011`, where 001–009 = lecture and 010+ = discussion),
  - junk detection (`DISREGARD`, `Empty Lecture`, `Empty Discussion`, very
    short),
  - lecture and discussion numbering,
  - topic from title, else from the covering slide deck, else "Untitled",
  - display name, subtitle, and library id
    (`demo301/fall-2026/lecture/005`),
  - owner rename overrides.
- **Section rules** in [Sections/](Sections/): usual meeting times and which
  recordings are shown, processed, and published.
- **Slide deck mapping:** instructor file names (`lec07-lec8-SQL.pdf`) →
  lecture ranges and standard names (`07-08-sql.pdf`).
- **Course and term slugs** matching the extension (`demo301`, `fall-2026`).

## Tests

`Tests/LecternCoreTests`: both `fileUnder` formats, junk, numbering gaps,
topics from slides, renames, deck ranges.
