import Foundation
import LecternCore
@testable import LecternLibrary

// Made-up old folder for the migration tests. Nothing here is real course material, and the recording link is fake.

/// Writes `files` (relative path to text) into a new temporary folder and returns its URL. Callers remove it when done.
func makeLegacyFolder(_ files: [String: String]) throws -> URL {
    let root = FileManager.default.temporaryDirectory.appending(path: "lectern-migration-\(UUID().uuidString)", directoryHint: .isDirectory)
    for (path, text) in files {
        let url = root.appending(path: path, directoryHint: .notDirectory)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
    return root
}

/// DEMO 101 in Fall 2030, from the shared fixtures, with the discussion choice given.
func demoMigration(folder: String = "demo101", discussions: DiscussionChoice = .all) -> MigrationCourse {
    var course = demoCourse()
    course.discussionChoice = discussions
    return MigrationCourse(folder: folder, course: course)
}

/// Made-up transcript text in the shape of the old folder: a heading, the body lines, then the trailing front matter. The front matter includes a recording link and a hash, which must never reach the library.
func legacyTranscript(lines: [String], lecture: Int, timed: Bool, course: String = "DEMO 101", term: String = "2030-fall", date: String = "2030-09-03") -> String {
    let heading = timed ? "## Timestamped transcript" : "## Transcript"
    let frontMatter = [
        "---",
        "course: '\(course)'",
        "term: '\(term)'",
        "lecture: \(lecture)",
        "date: '\(date)'",
        "source_url: 'https://recordings.example.invalid/fake-recording'",
        "captured_at: '2030-09-03T18:00:00Z'",
        "transcript_sha256: 'made-up'",
        "---",
        "",
    ]
    return ([heading, ""] + lines + [""] + frontMatter).joined(separator: "\n")
}

/// The made-up old folder for the plan tests. It has a pair, a timestamped-only copy with the wrong course, a plain-only copy, a pair whose copies differ, decks that match and don't, readings, a note, and files outside the course folder.
func planFixture() -> [String: String] {
    [
        "README.md": "# old readme\n",
        ".drive-sync.json": "{}\n",
        "scripts/sync.py": "print('made up')\n",
        "demo101/001.md": legacyTranscript(lines: ["Welcome back.", "Graph walks start here."], lecture: 1, timed: false),
        "demo101/timestamped/001.md": legacyTranscript(lines: ["[00:00] Welcome back.", "[00:09] Graph walks start here."], lecture: 1, timed: true),
        "demo101/002.md": legacyTranscript(lines: ["Sorting by keys."], lecture: 2, timed: false),
        "demo101/timestamped/002.md": legacyTranscript(lines: ["[00:00] Sorting by keys."], lecture: 2, timed: true),
        "demo101/timestamped/003.md": legacyTranscript(lines: ["[00:00] Third lecture words."], lecture: 3, timed: true, course: "DEMO 999"),
        "demo101/004.md": legacyTranscript(lines: ["Plain only, no timestamps."], lecture: 4, timed: false),
        "demo101/005.md": legacyTranscript(lines: ["Plain copy with extra words here."], lecture: 5, timed: false),
        "demo101/timestamped/005.md": legacyTranscript(lines: ["[00:00] Timed copy."], lecture: 5, timed: true),
        "demo101/discussions/001.md": legacyTranscript(lines: ["Discussion words."], lecture: 1, timed: false),
        "demo101/discussions/timestamped/001.md": legacyTranscript(lines: ["[00:00] Discussion words."], lecture: 1, timed: true),
        "demo101/slides/001-graph-walks.pdf": "%PDF-fake one",
        "demo101/slides/002-003-sorting.pdf": "%PDF-fake two",
        "demo101/slides/015-hash-indexes.pdf": "%PDF-fake fifteen",
        "demo101/slides/midterm-review.pdf": "%PDF-fake review",
        "demo101/slides/discussions/01-intro-lab.pdf": "%PDF-fake lab",
        "demo101/readings/01-paper.pdf": "%PDF-fake paper",
        "demo101/readings/background/00-primer.pdf": "%PDF-fake primer",
        "demo101/notes/001.md": "# Notes\n\nMade-up notes.\n",
        "demo101/misc.txt": "not a known file\n",
    ]
}
