# Migration

One-time import of `~/Documents/lecture-transcripts` (read only) into the `lectern-library` layout (T-23). Planning reads the old folders and writes nothing. `MigrationPlan.write(to:slideText:)` is the only step that writes, and it runs only when called with a library folder. It isn't run on real data yet: the owner approves the dry run first. Format: [COURSE_REPO.md](../../../../docs/COURSE_REPO.md), "Migration from `lecture-transcripts`".

| File | Types |
| --- | --- |
| `LibraryMigration.swift` | `LibraryMigration.plan(courses:legacyRoot:recordings:)`, `MigrationCourse` (old folder and course) |
| `MigrationTypes.swift` | `MigrationItem`, `MigrationKind`, `MigrationStatus`, `MigrationFile`, `MigrationError`, `SlideTextExtractor` |
| `MigrationPlan.swift` | `MigrationPlan` (items, files, `write(to:slideText:)`) |
| `MigrationSummary.swift` | `MigrationPlan.summary`: the dry-run report |
| `MigrationPlanner.swift` | `MigrationPlanner`: every course, then the root index |
| `CourseMigration.swift` | `CourseMigration`, `TranscriptPair`, `SlideDeck`: one course's pairs, decks, entries, and files |
| `DiscussionSectionMatch.swift` | `DiscussionSectionMatch`: matches a section discussion to Leccap recordings by calendar day, and gives the unmatched reason |
| `LegacyFolder.swift` | `LegacyFolder`: lists and reads the old folder |
| `LegacyRole.swift` | `LegacyRole`: what an old file is, from its path |
| `LegacyTranscript.swift` | `LegacyTranscript`: caption lines, trailing front matter, words, and dates |
| `LegacySlideName.swift` | `LegacySlideName`: lecture and discussion deck names |

## Rules

- **Read only:** the old folder is never written, and git isn't used.
- **Nothing is written by planning.** `write` checks every target first and throws before writing anything if a path exists or two planned files share one.
- **Transcripts:** the timestamped copy is the body. The plain copy must have the same words, otherwise the item is ambiguous. Plain-only copies are skipped, because they have no timestamps. Front matter keys other than `course`, `term`, `lecture`, and `date` are never kept, so `source_url` and the hash never reach the library.
- **Durations** come from the last caption time, so they are approximate.
- **Discussions:** `course.discussionChoice` decides. `all` files them under `discussions/unsorted/`, because the old folders don't record sections. `section(n)` files them under `n` and matches each one by date: it is ready only when exactly one Leccap recording of section `n` in the same course falls on the same calendar day (America/Detroit). Junk recordings don't count, and hidden ones do (and the discussion is then skipped). Zero or two or more matches leave it unmatched, with the reason in the summary, and it is still planned under `n`, so nothing is dropped. The match is a pure step over the `recordings` passed in, with no network. Callers that pass no recordings (the dry run and the write tests) see every section discussion as unmatched. `none` skips them and their slide decks.
- **Lectern's names:** an old lecture matches the one non-junk Leccap lecture of the course with the same number; a section discussion matches by date as above. A matched transcript is named with the recording's number and topic (the owner's rename first), so it lands where publishing writes it. A match whose transcript is already final is skipped, because publishing writes Lectern's own copy; a match the owner hid is skipped too. Unmatched transcripts keep the slide deck's topic.
- **Slides:** lecture decks are `NNN(-MMM)?-topic.pdf` and discussion decks `NN(.N)?-topic.pdf`. A deck with no matching transcript is unmatched but still migrated. `SlideDeckName` isn't used, because it reads a leading `NNN` as a discussion number unless the name starts with `lec`.
- **Slide text** is planned as `slides/<stem>.md`, and the text comes from an injected `SlideTextExtractor`. LecternLibrary can't depend on LecternSlides, so the app passes the extractor. A dry run passes none.
- **Readings and notes** are copied as they are.

## Tests

- [MigrationTranscriptTests.swift](../../../../Tests/LecternLibraryTests/MigrationTranscriptTests.swift): caption parsing, plain and timestamped word matching, dates in the course time zone.
- [MigrationNamingTests.swift](../../../../Tests/LecternLibraryTests/MigrationNamingTests.swift): deck names and old-folder roles.
- [MigrationPlanTests.swift](../../../../Tests/LecternLibraryTests/MigrationPlanTests.swift): every item's new path and status on made-up input, the discussion choices, the summary, and the indexes.
- [MigrationLecternNameTests.swift](../../../../Tests/LecternLibraryTests/MigrationLecternNameTests.swift): matched transcripts take Lectern's number and topic, final ones are left to publishing, hidden ones are skipped.
- [MigrationSectionMatchTests.swift](../../../../Tests/LecternLibraryTests/MigrationSectionMatchTests.swift): section discussions matched to fake recordings by date: one match, none, two, junk and hidden recordings, other courses, sections, and lectures, the Detroit day, and the summary's reason.
- [MigrationWriteTests.swift](../../../../Tests/LecternLibraryTests/MigrationWriteTests.swift): the write step in temporary folders only, including refusing to overwrite.
- [MigrationDryRunTests.swift](../../../../Tests/LecternLibraryTests/MigrationDryRunTests.swift): the real dry run. It runs only with `LECTERN_MIGRATION_DRY_RUN=1`, takes the course folders from `LECTERN_MIGRATION_COURSES` (such as `demo301,demo402`), and prints the summary.
- [MigrationTestData.swift](../../../../Tests/LecternLibraryTests/MigrationTestData.swift): made-up old folders and transcripts.
