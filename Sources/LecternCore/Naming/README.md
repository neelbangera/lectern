# Naming

Pure rules that turn a course's raw Leccap recordings into kind, number, topic,
display name, subtitle, and library id (plan
[§3 rules 1–6](../../../../docs/IMPLEMENTATION_PLAN.md), ported from the
extension's `identity-derivation.ts`). **No I/O:** no network, files, or UI.
The Leccap parser maps its output to `RawRecording`; the orchestrator stores
the `NamedRecording` results.

| File | Types |
| --- | --- |
| `RawRecording.swift` | `RawRecording`: Leccap id, title, start, `fileUnder` (input) |
| `NamedRecording.swift` | `NamedRecording`: kind, section, junk, number, topic, instructor, display name, subtitle, library id (output) |
| `RecordingNaming.swift` | `RecordingNaming.name(...)`, `courseSlug(code:)`, `termSlug(term:)` |

## Rules

- **Kind and section** come from `fileUnder`: `Lecture - 001`,
  `Discussion - 012`, or `TEST 202 011` with no kind word (001–009 is a
  lecture, 010 and up a discussion). With no usable `fileUnder`, a leading
  `Lecture` or `Discussion` in the title decides, and otherwise it's a lecture.
- **Junk** when the title contains `DISREGARD`, `Empty Lecture`, or
  `Empty Discussion`, in any case. Junk takes no number, topic, or names.
- **Numbers:** a lecture's leading title number (`05 Hash-based Indexing`)
  wins. Otherwise it takes the next number after the previous lecture, in
  start order. Discussions count up in start order within their section.
- **Topic:** the title text after the leading number, minus a trailing
  `, Instructor`; else the deck topic for that lecture number; else
  `Untitled`. Decks only cover lectures.
- **Names:** `EECS 484 · Lecture 05 · Topic`, and the subtitle
  `Tue Sep 15 · Almomani` or `Fri Sep 11 · Section 012` in the course's time
  zone. Library ids are `eecs484/fall-2026/lecture/005` and
  `eecs484/fall-2026/discussion/012/01`.
- **Renames** replace the display name of a recording and nothing else.

## Not done yet

- Short-duration junk. `RawRecording` has no duration, and the plan gives no
  threshold.
- Explicit title numbers in `Lecture: 5` or `Discussion 3` form. The extension
  reads them; the plan reads only a leading number, and discussions use date
  order.

## Tests

[RecordingNamingTests.swift](../../../../Tests/LecternCoreTests/RecordingNamingTests.swift):
both site-page answer keys, deck topics, renames, subtitles, and `fileUnder`
formats.
