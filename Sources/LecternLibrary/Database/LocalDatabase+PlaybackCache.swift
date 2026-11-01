import GRDB
import LecternCore

extension LocalDatabase {
    /// Caches Leccap's playback info for a recording, replacing any earlier copy.
    public func cachePlaybackInfo(_ info: PlaybackInfo, recordingID: Int) throws {
        let json = try Self.encodeJSON(info)
        try queue.write { db in
            try Self.requireRecording(recordingID, in: db)
            try db.execute(sql: """
                INSERT INTO playback_cache (recordingID, json) VALUES (?, ?)
                ON CONFLICT(recordingID) DO UPDATE SET json = excluded.json
                """, arguments: [recordingID, json])
        }
    }

    /// The cached playback info for a recording, or nil when none is cached.
    public func cachedPlaybackInfo(recordingID: Int) throws -> PlaybackInfo? {
        try queue.read { db in
            guard let json = try String.fetchOne(
                db,
                sql: "SELECT json FROM playback_cache WHERE recordingID = ?",
                arguments: [recordingID]
            ) else {
                return nil
            }
            return try Self.decodeJSON(PlaybackInfo.self, from: json)
        }
    }
}
