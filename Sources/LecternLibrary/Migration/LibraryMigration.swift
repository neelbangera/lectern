import Foundation
import LecternCore

/// Plans the one-time import of `lecture-transcripts` into the `lectern-library` layout (T-23). Planning only reads the old folder. `MigrationPlan.write(to:slideText:)` is the only step that writes, and only when it is called.
public enum LibraryMigration {
    /// Plans every course in `courses` from its folder under `legacyRoot`. `recordings` are the Leccap recordings, used to match section discussions by date; without them, every section discussion is unmatched. Throws when `legacyRoot` doesn't exist.
    public static func plan(courses: [MigrationCourse], legacyRoot: URL, recordings: [Recording] = []) throws -> MigrationPlan {
        guard FileManager.default.fileExists(atPath: legacyRoot.path) else {
            throw MigrationError.missingSource(legacyRoot.path)
        }
        return try MigrationPlanner(courses: courses, legacy: LegacyFolder(root: legacyRoot), recordings: recordings).plan()
    }
}

/// A course in `lecture-transcripts` and the library course it becomes. `course.discussionChoice` decides which discussions migrate.
public struct MigrationCourse: Sendable, Hashable {
    /// Folder in `lecture-transcripts`, such as `eecs484`.
    public var folder: String
    /// The course as the library names it: code, term, slugs, and discussion choice.
    public var course: Course

    /// Creates a migration entry for the course in `folder`.
    public init(folder: String, course: Course) {
        self.folder = folder
        self.course = course
    }
}
