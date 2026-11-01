import GRDB

extension LocalDatabase {
    /// The saved settings for a course, or the defaults when none are saved.
    public func courseSettings(courseID: Int) throws -> CourseSettings {
        try queue.read { db in
            guard let row = try Row.fetchOne(db, sql: """
                SELECT discussionChoice, slideFolderID FROM settings WHERE courseID = ?
                """, arguments: [courseID]) else {
                return CourseSettings()
            }
            return CourseSettings(storedChoice: row["discussionChoice"], slideFolderID: row["slideFolderID"])
        }
    }

    /// Saves a course's settings, replacing any earlier ones.
    public func setCourseSettings(_ settings: CourseSettings, courseID: Int) throws {
        try queue.write { db in
            try db.execute(sql: """
                INSERT INTO settings (courseID, discussionChoice, slideFolderID) VALUES (?, ?, ?)
                ON CONFLICT(courseID) DO UPDATE SET
                    discussionChoice = excluded.discussionChoice, slideFolderID = excluded.slideFolderID
                """, arguments: [courseID, settings.storedChoice, settings.slideFolderID])
        }
    }
}
