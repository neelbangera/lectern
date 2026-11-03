import GRDB
import LecternCore

extension LocalDatabase {
    /// Saves a recording's transcript and its state together. A temporary transcript never replaces a final one; returns false when it would have.
    @discardableResult
    public func saveTranscript(_ segments: [TranscriptSegment], state: TranscriptState, recordingID: Int) throws -> Bool {
        let json = try Self.encodeJSON(segments)
        return try queue.write { db in
            try Self.requireRecording(recordingID, in: db)
            let current = try String.fetchOne(
                db, sql: "SELECT transcriptState FROM recordings WHERE id = ?", arguments: [recordingID]
            )
            if state != .final, current == TranscriptState.final.rawValue {
                return false
            }
            try db.execute(sql: """
                INSERT INTO transcripts (recordingID, json) VALUES (?, ?)
                ON CONFLICT(recordingID) DO UPDATE SET json = excluded.json
                """, arguments: [recordingID, json])
            try db.execute(
                sql: "UPDATE recordings SET transcriptState = ? WHERE id = ?",
                arguments: [state.rawValue, recordingID]
            )
            return true
        }
    }

    /// The saved transcript of a recording, or nil when it has none. Its state is the recording's `transcriptState`.
    public func transcript(recordingID: Int) throws -> [TranscriptSegment]? {
        try queue.read { db in
            try String.fetchOne(db, sql: "SELECT json FROM transcripts WHERE recordingID = ?", arguments: [recordingID])
        }
        .map { try Self.decodeJSON([TranscriptSegment].self, from: $0) }
    }

    /// The recording with this Leccap id, with the owner's rename applied, or nil when none is saved.
    public func recording(id: Int) throws -> Recording? {
        try queue.read { db in
            try Row.fetchOne(db, sql: """
                SELECT recordings.*, renames.name AS renameOverride
                FROM recordings LEFT JOIN renames ON renames.recordingID = recordings.id
                WHERE recordings.id = ?
                """, arguments: [id]).map(Self.recording(from:))
        }
    }
}
