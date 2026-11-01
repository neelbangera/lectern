# Database

The app's local state in SQLite, through GRDB 7's `DatabaseQueue`. Lives at
`~/Library/Application Support/Lectern/lectern.sqlite`. Plan:
[IMPLEMENTATION_PLAN.md](../../../docs/IMPLEMENTATION_PLAN.md) §9.

Holds courses, recordings, per-course settings (discussion choice, slide
folder), owner renames and hidden flags, the playback-info cache (JSON), and
the `jobs` table that the queue (T-15) will drive. Only this folder imports
GRDB.

| File | Contents |
| --- | --- |
| `LocalDatabase.swift` | `LocalDatabase` (open a file or memory, keep the queue), `LocalDatabaseError`, JSON helpers |
| `LocalDatabaseSchema.swift` | Migrations, one per table |
| `LocalDatabase+Courses.swift` | `upsertCourse`, `courses` |
| `CourseSettings.swift` | `CourseSettings` (discussion choice and slide folder for one course) |
| `LocalDatabase+Settings.swift` | `courseSettings`, `setCourseSettings` |
| `LocalDatabase+Recordings.swift` | upsert from Leccap, list by course, transcript state, hidden flag, rename |
| `LocalDatabase+PlaybackCache.swift` | `cachePlaybackInfo`, `cachedPlaybackInfo` |

## Rules

- A recording upsert writes Leccap's fields only. Transcript state, hidden
  flag, and rename belong to the app and survive refreshes.
- A course upsert writes catalog fields only. Settings go through
  `setCourseSettings`.
- Schema changes are new migrations at the end of `LocalDatabaseSchema.swift`.
  Never edit a shipped migration.
- The `jobs` table has (kind, key) unique and no API yet; T-15 adds the queue.
- Calls are synchronous and block on the queue. Run them off the main thread.
- Tests use `LocalDatabase.inMemory()`. File tests use a temporary folder that
  is removed afterwards.
