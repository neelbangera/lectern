# LecternLibraryTests

Unit tests for `LecternLibrary`. See [../README.md](../README.md) for what each test target covers and the rule against real data in fixtures.

- `LibrarySlugTests`, `LibraryPathTests`, `LibraryEntryTests`, `LibraryIndexTests`: golden text for slugs, paths, lecture and discussion Markdown, and README indexes, all in the test files as string literals.
- `LibraryFormatTests`: dates in the course time zone, `mm:ss` clocks, YAML quoting, and table cells.
- `LibraryTestData.swift`: made-up course and dates shared by those tests. Don't add real course material here.
- `LocalDatabaseSchemaTests`: every table exists, the job table's (kind, key) uniqueness, and a file database keeps its data after reopening.
- `LocalDatabaseRepositoryTests`: courses, settings, recordings, owner state kept across upserts, and the playback cache, against in-memory databases.
- `LocalDatabaseTestData.swift`: made-up recordings, a seeded in-memory database, and a temporary folder helper that removes itself. Used by the local database tests.
- `LecternLibraryTests.swift`: smoke test that the target builds.
