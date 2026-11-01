# Files

Pure functions that write the text of library files: lecture and discussion
Markdown with YAML front matter, the course and root README indexes, repository
paths, relative links, and file-name slugs. **No I/O:** no disk, git, or
database. The publisher (T-22) and migration (T-23) write these results into
`~/Documents/lectern-library`. Format: [COURSE_REPO.md](../../../docs/COURSE_REPO.md).

| File | Types |
| --- | --- |
| `LibrarySlug.swift` | `LibrarySlug` (display text to `lowercase-hyphen` slug) |
| `LibraryPath.swift` | `LibraryPath` (course folders, index paths, relative links) |
| `LibraryEntry.swift` | `LibraryEntry` (one lecture or discussion: its path, title, and Markdown) |
| `LibraryIndex.swift` | `LibraryIndex` (course README and root README) |
| `LibraryFormat.swift` | internal helpers: days in the course time zone, `mm:ss` clocks, YAML values, table cells |

Tests are in [Tests/LecternLibraryTests](../../../Tests/LecternLibraryTests/).
They compare against hand-written golden text, using made-up course data only.
