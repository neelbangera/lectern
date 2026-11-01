import Foundation
import LecternCore
import Testing
@testable import LecternLibrary

// The dry run against the owner's real lecture-transcripts folder. It does nothing unless LECTERN_MIGRATION_DRY_RUN=1 is set. It reads the folder, prints the summary, and writes nothing.

/// A course for the dry run. Canvas ids and Leccap keys aren't needed for library paths, so they are left as placeholders.
private func dryRunCourse(folder: String, code: String) -> MigrationCourse {
    MigrationCourse(folder: folder, course: Course(
        id: 0,
        code: code,
        slug: folder,
        term: "Fall 2026",
        termSlug: "fall-2026",
        sitekey: "",
        isFollowed: true,
        discussionChoice: .all
    ))
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["LECTERN_MIGRATION_DRY_RUN"] == "1"))
func migrationDryRunPrintsTheSummary() throws {
    let root = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Documents/lecture-transcripts", directoryHint: .isDirectory)
    let plan = try LibraryMigration.plan(courses: [
        dryRunCourse(folder: "eecs484", code: "EECS 484"),
        dryRunCourse(folder: "eecs491", code: "EECS 491"),
    ], legacyRoot: root)
    print(plan.summary)
    #expect(!plan.items.isEmpty)
}
