import GRDB
import LecternCore

extension LocalDatabase {
    /// Saves a course's catalog fields. Its discussion choice and slide folder are kept by `setCourseSettings`.
    public func upsertCourse(_ course: Course) throws {
        let sections = try Self.encodeJSON(course.sections)
        try queue.write { db in
            try db.execute(sql: """
                INSERT INTO courses (id, code, slug, term, termSlug, sitekey, isFollowed, sections)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    code = excluded.code, slug = excluded.slug, term = excluded.term,
                    termSlug = excluded.termSlug, sitekey = excluded.sitekey,
                    isFollowed = excluded.isFollowed, sections = excluded.sections
                """, arguments: [
                    course.id, course.code, course.slug, course.term, course.termSlug,
                    course.sitekey, course.isFollowed, sections,
                ])
        }
    }

    /// All saved courses, sorted by code, with their settings applied.
    public func courses() throws -> [Course] {
        try queue.read { db in
            try Row.fetchAll(db, sql: """
                SELECT courses.*, settings.discussionChoice, settings.slideFolderID
                FROM courses LEFT JOIN settings ON settings.courseID = courses.id
                ORDER BY courses.code
                """).map(Self.course(from:))
        }
    }

    /// Reads a course from a row of `courses` joined with `settings`.
    private static func course(from row: Row) throws -> Course {
        let settings = CourseSettings(storedChoice: row["discussionChoice"], slideFolderID: row["slideFolderID"])
        return Course(
            id: row["id"],
            code: row["code"],
            slug: row["slug"],
            term: row["term"],
            termSlug: row["termSlug"],
            sitekey: row["sitekey"],
            isFollowed: row["isFollowed"],
            discussionChoice: settings.discussionChoice,
            slideFolderID: settings.slideFolderID,
            sections: try decodeJSON([CourseSection].self, from: row["sections"])
        )
    }
}
