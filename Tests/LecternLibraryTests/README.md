# LecternLibraryTests

Unit tests for `LecternLibrary`. See [../README.md](../README.md) for what each test target covers and the rule against real data in fixtures.

- `LibrarySlugTests`, `LibraryPathTests`, `LibraryEntryTests`, `LibraryIndexTests`: golden text for slugs, paths, lecture and discussion Markdown, and README indexes, all in the test files as string literals.
- `LibraryFormatTests`: dates in the course time zone, `mm:ss` clocks, YAML quoting, and table cells.
- `LibraryTestData.swift`: made-up course and dates shared by those tests. Don't add real course material here.
- `LecternLibraryTests.swift`: smoke test that the target builds.
