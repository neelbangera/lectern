# Database

The app's local state in SQLite, through GRDB 7's `DatabaseQueue`. Lives at
`~/Library/Application Support/Lectern/lectern.sqlite`. Plan:
[IMPLEMENTATION_PLAN.md](../../../docs/IMPLEMENTATION_PLAN.md) §9.

Holds courses, recordings, transcripts, slide deck records, published paths, per-course settings (discussion choice, slide
folder), owner renames and hidden flags, the playback-info cache (JSON), and
the `jobs` table that `LecternWorker`'s queue drives. Only this folder imports
GRDB.

| File | Contents |
| --- | --- |
| `LocalDatabase.swift` | `LocalDatabase` (open a file or memory, keep the queue), `LocalDatabaseError`, JSON helpers |
| `LocalDatabaseSchema.swift` | Migrations, one per table |
| `LocalDatabase+Courses.swift` | `upsertCourse`, `courses` |
| `CourseSettings.swift` | `CourseSettings` (discussion choice and slide folder for one course) |
| `LocalDatabase+Settings.swift` | `courseSettings`, `setCourseSettings` |
| `LocalDatabase+Recordings.swift` | upsert from Leccap, list by course, transcript state, hidden flag, rename, and all renames by id |
| `LocalDatabase+PlaybackCache.swift` | `cachePlaybackInfo`, `cachedPlaybackInfo` |
| `LocalDatabase+Transcripts.swift` | `saveTranscript` (segments and state together; a temporary one never replaces a final one), `transcript`, `recording(id:)` |
| `LocalDatabase+Pipeline.swift` | slide deck records per Drive folder (JSON), published library paths, `failedJobs` |
| `JobRecord.swift` | `JobRecord` (one `jobs` row), `JobState` |
| `LocalDatabase+Jobs.swift` | `enqueueJob`, `requeueJob`, `claimJob`, `finishJob`, `failJob`, `releaseJob`, `recoverRunningJobs`, `dueJobKinds`, `job` |

## Rules

- A recording upsert writes Leccap's fields only. Transcript state, hidden
  flag, and rename belong to the app and survive refreshes.
- A course upsert writes catalog fields only. Settings go through
  `setCourseSettings`.
- Schema changes are new migrations at the end of `LocalDatabaseSchema.swift`.
  Never edit a shipped migration.
- `jobs` has (kind, key) unique. `enqueueJob` dedupes against a row in any
  state. Only `requeueJob` reuses a succeeded or failed row. `claimJob` returns
  nil while a job of the same kind is running.
- Calls are synchronous and block on the queue. Run them off the main thread.
- Tests use `LocalDatabase.inMemory()`. File tests use a temporary folder that
  is removed afterwards.
