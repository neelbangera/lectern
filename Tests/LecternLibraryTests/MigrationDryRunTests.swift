import Foundation
import LecternCore
import Testing
@testable import LecternLibrary

// The dry run against the owner's real lecture-transcripts folder. It does nothing unless LECTERN_MIGRATION_DRY_RUN=1 is set. LECTERN_MIGRATION_COURSES lists the course folders, such as `demo301,demo402`, so real course names stay out of the repository. It reads the folder, prints the summary, and writes nothing.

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

/// `DEMO 301` for `demo301`: the letters upper-cased, a space, then the digits.
private func courseCode(forFolder folder: String) -> String {
    let letters = folder.prefix { $0.isLetter }
    return "\(letters.uppercased()) \(folder.dropFirst(letters.count))"
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["LECTERN_MIGRATION_DRY_RUN"] == "1"))
func migrationDryRunPrintsTheSummary() throws {
    let root = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Documents/lecture-transcripts", directoryHint: .isDirectory)
    let folders = (ProcessInfo.processInfo.environment["LECTERN_MIGRATION_COURSES"] ?? "")
        .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    try #require(!folders.isEmpty, "Set LECTERN_MIGRATION_COURSES, such as demo301,demo402")
    let plan = try LibraryMigration.plan(courses: folders.map { dryRunCourse(folder: $0, code: courseCode(forFolder: $0)) }, legacyRoot: root)
    print(plan.summary)
    #expect(!plan.items.isEmpty)
}
