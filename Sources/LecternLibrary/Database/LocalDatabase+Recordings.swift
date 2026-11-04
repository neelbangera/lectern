import GRDB
import LecternCore

extension LocalDatabase {
    /// Saves Leccap's view of recordings. Existing rows keep their transcript state, hidden flag, and rename.
    public func upsertRecordings(_ recordings: [Recording]) throws {
        try queue.write { db in
            for recording in recordings {
                try db.execute(sql: """
                    INSERT INTO recordings (id, playerKey, courseID, rawTitle, fileUnder, start, duration,
                        kind, section, isJunk, isHidden, number, topic, captionStatus, transcriptState)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET
                        playerKey = excluded.playerKey, courseID = excluded.courseID,
                        rawTitle = excluded.rawTitle, fileUnder = excluded.fileUnder,
                        start = excluded.start, duration = excluded.duration, kind = excluded.kind,
                        section = excluded.section, isJunk = excluded.isJunk, number = excluded.number,
                        topic = excluded.topic, captionStatus = excluded.captionStatus
                    """, arguments: [
                        recording.id, recording.playerKey, recording.courseID, recording.rawTitle,
                        recording.fileUnder, recording.start, recording.duration, recording.kind.rawValue,
                        recording.section, recording.isJunk, recording.isHidden, recording.number,
                        recording.topic, recording.captionStatus, recording.transcriptState.rawValue,
                    ])
            }
        }
    }

    /// Recordings in a course, earliest first, with the owner's rename applied.
    public func recordings(courseID: Int) throws -> [Recording] {
        try queue.read { db in
            try Row.fetchAll(db, sql: """
                SELECT recordings.*, renames.name AS renameOverride
                FROM recordings LEFT JOIN renames ON renames.recordingID = recordings.id
                WHERE recordings.courseID = ?
                ORDER BY recordings.start
                """, arguments: [courseID]).map(Self.recording(from:))
        }
    }

    /// Records how far a recording's transcript has got.
    public func setTranscriptState(_ state: TranscriptState, recordingID: Int) throws {
        try queue.write { db in
            try Self.requireRecording(recordingID, in: db)
            try db.execute(
                sql: "UPDATE recordings SET transcriptState = ? WHERE id = ?",
                arguments: [state.rawValue, recordingID]
            )
        }
    }

    /// Sets or clears the owner's hidden flag for a recording.
    public func setHidden(_ isHidden: Bool, recordingID: Int) throws {
        try queue.write { db in
            try Self.requireRecording(recordingID, in: db)
            try db.execute(sql: "UPDATE recordings SET isHidden = ? WHERE id = ?", arguments: [isHidden, recordingID])
        }
    }

    /// Sets the owner's display name for a recording, or clears it with nil.
    public func setRenameOverride(_ name: String?, recordingID: Int) throws {
        try queue.write { db in
            try Self.requireRecording(recordingID, in: db)
            if let name {
                try db.execute(sql: """
                    INSERT INTO renames (recordingID, name) VALUES (?, ?)
                    ON CONFLICT(recordingID) DO UPDATE SET name = excluded.name
                    """, arguments: [recordingID, name])
            } else {
                try db.execute(sql: "DELETE FROM renames WHERE recordingID = ?", arguments: [recordingID])
            }
        }
    }

    /// The owner's display names by recording id, for the recordings that have one.
    public func renameOverrides() throws -> [Int: String] {
        try queue.read { db in
            let rows = try Row.fetchAll(db, sql: "SELECT recordingID, name FROM renames")
            return Dictionary(rows.map { ($0["recordingID"], $0["name"]) }, uniquingKeysWith: { _, latest in latest })
        }
    }

    /// Throws `unknownRecording` unless a recording with this id is saved.
    static func requireRecording(_ id: Int, in db: Database) throws {
        let exists = try Bool.fetchOne(db, sql: "SELECT EXISTS (SELECT 1 FROM recordings WHERE id = ?)", arguments: [id])
        guard exists == true else { throw LocalDatabaseError.unknownRecording(id: id) }
    }

    /// Reads a recording from a row of `recordings` joined with `renames`.
    static func recording(from row: Row) throws -> Recording {
        let kindName: String = row["kind"]
        let stateName: String = row["transcriptState"]
        guard let kind = RecordingKind(rawValue: kindName) else {
            throw LocalDatabaseError.invalidValue(column: "kind")
        }
        guard let transcriptState = TranscriptState(rawValue: stateName) else {
            throw LocalDatabaseError.invalidValue(column: "transcriptState")
        }
        return Recording(
            id: row["id"],
            playerKey: row["playerKey"],
            courseID: row["courseID"],
            rawTitle: row["rawTitle"],
            fileUnder: row["fileUnder"],
            start: row["start"],
            duration: row["duration"],
            kind: kind,
            section: row["section"],
            isJunk: row["isJunk"],
            isHidden: row["isHidden"],
            number: row["number"],
            topic: row["topic"],
            renameOverride: row["renameOverride"],
            captionStatus: row["captionStatus"],
            transcriptState: transcriptState
        )
    }
}
