import GRDB

/// Table definitions. Each migration runs once, in order: add new ones at the end and never edit a shipped one.
enum LocalDatabaseSchema {
    /// Migrator that brings a database up to the current schema.
    static func migrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("createCourses") { db in
            try db.create(table: "courses") { t in
                t.primaryKey("id", .integer)
                t.column("code", .text).notNull()
                t.column("slug", .text).notNull().unique()
                t.column("term", .text).notNull()
                t.column("termSlug", .text).notNull()
                t.column("sitekey", .text).notNull()
                t.column("isFollowed", .boolean).notNull()
                // JSON array of `CourseSection`.
                t.column("sections", .text).notNull()
            }
        }

        migrator.registerMigration("createRecordings") { db in
            try db.create(table: "recordings") { t in
                t.primaryKey("id", .integer)
                t.column("playerKey", .text).notNull()
                t.column("courseID", .integer).notNull().indexed().references("courses")
                t.column("rawTitle", .text).notNull()
                t.column("fileUnder", .text)
                t.column("start", .datetime).notNull()
                t.column("duration", .double).notNull()
                t.column("kind", .text).notNull()
                t.column("section", .text)
                t.column("isJunk", .boolean).notNull()
                t.column("isHidden", .boolean).notNull()
                t.column("number", .integer)
                t.column("topic", .text)
                t.column("captionStatus", .text)
                t.column("transcriptState", .text).notNull()
            }
        }

        migrator.registerMigration("createSettings") { db in
            try db.create(table: "settings") { t in
                t.column("courseID", .integer).primaryKey().references("courses", onDelete: .cascade)
                t.column("discussionChoice", .text).notNull()
                t.column("slideFolderID", .text)
            }
        }

        migrator.registerMigration("createRenames") { db in
            // Owner-set display names. A row overrides the derived name and survives refreshes.
            try db.create(table: "renames") { t in
                t.column("recordingID", .integer).primaryKey().references("recordings", onDelete: .cascade)
                t.column("name", .text).notNull()
            }
        }

        migrator.registerMigration("createPlaybackCache") { db in
            // JSON text of a recording's `PlaybackInfo`.
            try db.create(table: "playback_cache") { t in
                t.column("recordingID", .integer).primaryKey().references("recordings", onDelete: .cascade)
                t.column("json", .text).notNull()
            }
        }

        migrator.registerMigration("createJobs") { db in
            // Background work. (kind, key) is unique, so the same job is never queued twice.
            try db.create(table: "jobs") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("kind", .text).notNull()
                t.column("key", .text).notNull()
                t.column("state", .text).notNull()
                t.column("attempts", .integer).notNull().defaults(to: 0)
                t.column("nextRunAt", .datetime).notNull()
                t.column("lastError", .text)
                t.uniqueKey(["kind", "key"])
            }
        }

        migrator.registerMigration("createPipelineTables") { db in
            // A recording's latest transcript: JSON text of `[TranscriptSegment]`. Its state is `recordings.transcriptState`.
            try db.create(table: "transcripts") { t in
                t.column("recordingID", .integer).primaryKey().references("recordings", onDelete: .cascade)
                t.column("json", .text).notNull()
            }
            // JSON text of the slide deck records sync keeps for one Drive folder.
            try db.create(table: "slide_decks") { t in
                t.column("folderID", .text).primaryKey()
                t.column("json", .text).notNull()
            }
            // The library path a recording was last published at, so a new topic moves the file.
            try db.create(table: "published") { t in
                t.column("recordingID", .integer).primaryKey().references("recordings", onDelete: .cascade)
                t.column("path", .text).notNull()
            }
        }

        return migrator
    }
}
