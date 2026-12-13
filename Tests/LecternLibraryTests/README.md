# LecternLibraryTests

Unit tests for `LecternLibrary`. See [../README.md](../README.md) for what each test target covers and the rule against real data in fixtures.

- `LibrarySlugTests`, `LibraryPathTests`, `LibraryEntryTests`, `LibraryIndexTests`: golden text for slugs, paths, lecture and discussion Markdown, and README indexes, all in the test files as string literals.
- `LibraryFormatTests`: dates in the course time zone, `mm:ss` clocks, YAML quoting, and table cells.
- `LibraryTestData.swift`: made-up course and dates shared by those tests. Don't add real course material here.
- `LocalDatabaseSchemaTests`: every table exists, the job table's (kind, key) uniqueness, and a file database keeps its data after reopening.
- `LocalDatabaseRepositoryTests`: courses, settings, recordings, owner state kept across upserts, and the playback cache, against in-memory databases.
- `LocalDatabaseTestData.swift`: made-up recordings, a seeded in-memory database, and a temporary folder helper that removes itself. Used by the local database tests.
- `LibraryPublisherTests.swift`: the publisher against a bare repository in a temporary folder: batching, debounce, final-transcript and hidden-section filtering, `git mv` renames (also with `context/` vocabulary files in one batch), offline retry, and path safety. Waits use a fake clock.
- `PublishingTestSupport.swift`: the temporary checkout and bare remote, and the fake clock, for the publisher tests only.
- `MigrationTranscriptTests.swift`, `MigrationNamingTests.swift`, `MigrationPlanTests.swift`, `MigrationSectionMatchTests.swift`, `MigrationLecternNameTests.swift`, `MigrationWriteTests.swift`: the migration from `lecture-transcripts` (T-23), on made-up old folders in temporary folders, and fake recordings for the section-date match. The write step is tested only there.
- `MigrationTestData.swift`: made-up old folder, transcripts, and a fake recording link that must never reach the output. Used by the migration tests.
- `MigrationDryRunTests.swift`: the dry run against the owner's real folder. It does nothing unless `LECTERN_MIGRATION_DRY_RUN=1` is set, reads the course folders from `LECTERN_MIGRATION_COURSES` (such as `demo301,demo402`) so real course names stay out of git, and prints the summary only.
- `LecternLibraryTests.swift`: smoke test that the target builds.
