import Foundation
import Testing
@testable import LecternLibrary

// The write step runs only in temporary folders here. It is never pointed at a real library.

@Test func writeCreatesTheFilesWithoutSlideTextUnlessAnExtractorIsGiven() throws {
    let root = try makeLegacyFolder(planFixture())
    let library = FileManager.default.temporaryDirectory.appending(path: "lectern-library-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer {
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.removeItem(at: library)
    }
    let plan = try LibraryMigration.plan(courses: [demoMigration()], legacyRoot: root)

    let written = try plan.write(to: library)
    #expect(written.contains("fall-2030/demo101/lectures/01-graph-walks.md"))
    #expect(written.contains("README.md"))
    #expect(!written.contains { $0.hasSuffix("slides/01-graph-walks.md") })

    let lecture = try String(contentsOf: library.appending(path: "fall-2030/demo101/lectures/01-graph-walks.md"), encoding: .utf8)
    #expect(lecture.contains("transcript_source: leccap"))
    #expect(lecture.contains("[00:00] Welcome back."))
    #expect(!lecture.contains("source_url"))
    #expect(!lecture.contains("recordings.example"))

    let copied = try Data(contentsOf: library.appending(path: "fall-2030/demo101/slides/01-graph-walks.pdf"))
    #expect(copied == Data("%PDF-fake one".utf8))
    #expect(!FileManager.default.fileExists(atPath: library.appending(path: "fall-2030/demo101/slides/01-graph-walks.md").path))
}

@Test func writeUsesTheExtractorForSlideText() throws {
    let root = try makeLegacyFolder(planFixture())
    let library = FileManager.default.temporaryDirectory.appending(path: "lectern-library-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer {
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.removeItem(at: library)
    }
    let plan = try LibraryMigration.plan(courses: [demoMigration()], legacyRoot: root)

    let written = try plan.write(to: library) { _ in "## Slide 1\n\nMade-up slide text.\n" }
    #expect(written.contains("fall-2030/demo101/slides/01-graph-walks.md"))
    let text = try String(contentsOf: library.appending(path: "fall-2030/demo101/slides/01-graph-walks.md"), encoding: .utf8)
    #expect(text == "## Slide 1\n\nMade-up slide text.\n")
}

@Test func writeRefusesToOverwriteAndWritesNothingWhenAPathExists() throws {
    let root = try makeLegacyFolder(planFixture())
    let library = FileManager.default.temporaryDirectory.appending(path: "lectern-library-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer {
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.removeItem(at: library)
    }
    let plan = try LibraryMigration.plan(courses: [demoMigration()], legacyRoot: root)
    _ = try plan.write(to: library)

    let before = try FileManager.default.subpathsOfDirectory(atPath: library.path).sorted()
    #expect(throws: MigrationError.self) {
        try plan.write(to: library)
    }
    #expect(try FileManager.default.subpathsOfDirectory(atPath: library.path).sorted() == before)
}

@Test func writeReplacesThePlaceholderRootIndex() throws {
    let root = try makeLegacyFolder(planFixture())
    let library = FileManager.default.temporaryDirectory.appending(path: "lectern-library-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer {
        try? FileManager.default.removeItem(at: root)
        try? FileManager.default.removeItem(at: library)
    }
    try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
    try Data("# Lectern library\n\n> Status: empty.\n".utf8).write(to: library.appending(path: "README.md"))
    let plan = try LibraryMigration.plan(courses: [demoMigration()], legacyRoot: root)

    let written = try plan.write(to: library)
    #expect(written.contains("README.md"))
    let index = try String(contentsOf: library.appending(path: "README.md"), encoding: .utf8)
    #expect(!index.contains("Status: empty"))
}
