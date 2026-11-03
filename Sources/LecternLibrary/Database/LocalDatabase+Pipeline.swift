import GRDB

extension LocalDatabase {
    /// The saved slide deck records of a Drive folder, as the JSON text the slide sync adapter wrote, or nil when none are saved.
    public func slideDecksJSON(folderID: String) throws -> String? {
        try queue.read { db in
            try String.fetchOne(db, sql: "SELECT json FROM slide_decks WHERE folderID = ?", arguments: [folderID])
        }
    }

    /// Replaces the slide deck records of a Drive folder with JSON text.
    public func setSlideDecksJSON(_ json: String, folderID: String) throws {
        try queue.write { db in
            try db.execute(sql: """
                INSERT INTO slide_decks (folderID, json) VALUES (?, ?)
                ON CONFLICT(folderID) DO UPDATE SET json = excluded.json
                """, arguments: [folderID, json])
        }
    }

    /// Library paths recordings were last published at, by recording id.
    public func publishedPaths() throws -> [Int: String] {
        try queue.read { db in
            let rows = try Row.fetchAll(db, sql: "SELECT recordingID, path FROM published")
            return Dictionary(rows.map { ($0["recordingID"], $0["path"]) }, uniquingKeysWith: { _, latest in latest })
        }
    }

    /// Records the library path a recording was published at.
    public func setPublishedPath(_ path: String, recordingID: Int) throws {
        try queue.write { db in
            try Self.requireRecording(recordingID, in: db)
            try db.execute(sql: """
                INSERT INTO published (recordingID, path) VALUES (?, ?)
                ON CONFLICT(recordingID) DO UPDATE SET path = excluded.path
                """, arguments: [recordingID, path])
        }
    }

    /// Jobs that used up their attempts, oldest id first.
    public func failedJobs() throws -> [JobRecord] {
        try queue.read { db in
            try Row.fetchAll(
                db, sql: "SELECT * FROM jobs WHERE state = ? ORDER BY id", arguments: [JobState.failed.rawValue]
            ).map(Self.jobRecord(from:))
        }
    }
}
