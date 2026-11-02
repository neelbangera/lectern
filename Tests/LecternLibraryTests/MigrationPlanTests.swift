import Foundation
import LecternCore
import Testing
@testable import LecternLibrary

/// The item whose sources include `source`.
private func item(_ plan: MigrationPlan, _ source: String) -> MigrationItem? {
    plan.items.first { $0.sources.contains(source) }
}

/// The reason text of an item that isn't ready, or nil.
private func reason(_ item: MigrationItem?) -> String? {
    switch item?.status {
    case .ambiguous(let text)?, .unmatched(let text)?, .skipped(let text)?:
        return text
    default:
        return nil
    }
}

@Test func everyOldFileGetsAnItemWithItsNewPath() throws {
    let root = try makeLegacyFolder(planFixture())
    defer { try? FileManager.default.removeItem(at: root) }
    let plan = try LibraryMigration.plan(courses: [demoMigration()], legacyRoot: root)

    let graphWalks = item(plan, "demo101/timestamped/001.md")
    #expect(graphWalks?.destination == "fall-2030/demo101/lectures/01-graph-walks.md")
    #expect(graphWalks?.status == .ready)
    #expect(graphWalks?.sources == ["demo101/001.md", "demo101/timestamped/001.md"])

    #expect(item(plan, "demo101/timestamped/002.md")?.destination == "fall-2030/demo101/lectures/02-sorting.md")
    #expect(item(plan, "demo101/timestamped/002.md")?.status == .ready)

    let wrongCourse = item(plan, "demo101/timestamped/003.md")
    #expect(wrongCourse?.destination == "fall-2030/demo101/lectures/03-sorting.md")
    #expect(reason(wrongCourse)?.contains("DEMO 999") == true)

    let plainOnly = item(plan, "demo101/004.md")
    #expect(plainOnly?.destination == nil)
    #expect(reason(plainOnly)?.contains("no [mm:ss] timestamps") == true)

    let differing = item(plan, "demo101/timestamped/005.md")
    #expect(differing?.destination == "fall-2030/demo101/lectures/05-untitled.md")
    #expect(reason(differing)?.contains("plain copy has 6 words") == true)
    #expect(reason(differing)?.contains("no slide deck") == true)

    let deck = item(plan, "demo101/slides/001-graph-walks.pdf")
    #expect(deck?.destination == "fall-2030/demo101/slides/01-graph-walks.pdf")
    #expect(deck?.status == .ready)
    #expect(item(plan, "demo101/slides/002-003-sorting.pdf")?.status == .ready)

    let unmatchedDeck = item(plan, "demo101/slides/015-hash-indexes.pdf")
    #expect(unmatchedDeck?.destination == "fall-2030/demo101/slides/15-hash-indexes.pdf")
    #expect(reason(unmatchedDeck)?.contains("lecture 15") == true)
    #expect(item(plan, "demo101/slides/midterm-review.pdf")?.status != .ready)

    let discussion = item(plan, "demo101/discussions/timestamped/001.md")
    #expect(discussion?.destination == "fall-2030/demo101/discussions/unsorted/01-intro-lab.md")
    #expect(reason(discussion)?.contains("unsorted") == true)
    #expect(item(plan, "demo101/slides/discussions/01-intro-lab.pdf")?.destination == "fall-2030/demo101/slides/discussions/01-intro-lab.pdf")
    #expect(item(plan, "demo101/slides/discussions/01-intro-lab.pdf")?.status == .ready)

    #expect(item(plan, "demo101/readings/01-paper.pdf")?.destination == "fall-2030/demo101/readings/01-paper.pdf")
    #expect(item(plan, "demo101/readings/background/00-primer.pdf")?.destination == "fall-2030/demo101/readings/background/00-primer.pdf")
    #expect(item(plan, "demo101/notes/001.md")?.destination == "fall-2030/demo101/notes/001.md")

    #expect(item(plan, "demo101/misc.txt")?.status == .skipped("not a known file in a course folder"))
    for outside in ["README.md", ".drive-sync.json", "scripts/sync.py"] {
        let skipped = item(plan, outside)
        #expect(skipped?.course == "")
        #expect(skipped?.destination == nil)
    }
}

@Test func planGeneratesCourseAndRootIndexesAndNeverCopiesRecordingDetails() throws {
    let root = try makeLegacyFolder(planFixture())
    defer { try? FileManager.default.removeItem(at: root) }
    let plan = try LibraryMigration.plan(courses: [demoMigration()], legacyRoot: root)

    let paths = plan.files.map(\.path)
    #expect(paths.contains("fall-2030/demo101/README.md"))
    #expect(paths.contains("README.md"))
    #expect(paths.contains("fall-2030/demo101/lectures/01-graph-walks.md"))

    let lecture = plan.files.first { $0.path == "fall-2030/demo101/lectures/01-graph-walks.md" }
    guard case .text(let markdown)? = lecture?.content else {
        Issue.record("the lecture file should be planned as text")
        return
    }
    #expect(markdown.contains("course: DEMO 101"))
    #expect(markdown.contains("slides: ../slides/01-graph-walks.pdf"))
    #expect(markdown.contains("[00:09] Graph walks start here."))
    for text in plan.files.compactMap({ file -> String? in
        if case .text(let text) = file.content { return text }
        return nil
    }) {
        #expect(!text.contains("source_url"))
        #expect(!text.contains("captured_at"))
        #expect(!text.contains("transcript_sha256"))
        #expect(!text.contains("recordings.example"))
    }
}

@Test func sectionChoiceFilesDiscussionsUnderThatSection() throws {
    let root = try makeLegacyFolder(planFixture())
    defer { try? FileManager.default.removeItem(at: root) }
    let plan = try LibraryMigration.plan(courses: [demoMigration(discussions: .section("012"))], legacyRoot: root)

    let discussion = item(plan, "demo101/discussions/timestamped/001.md")
    #expect(discussion?.destination == "fall-2030/demo101/discussions/012/01-intro-lab.md")
    #expect(discussion?.status == .unmatched("no recording of section 012 on 2030-09-03 to match by date"))
}

@Test func noneChoiceLeavesOutEveryDiscussionAndDiscussionDeck() throws {
    let root = try makeLegacyFolder(planFixture())
    defer { try? FileManager.default.removeItem(at: root) }
    let plan = try LibraryMigration.plan(courses: [demoMigration(discussions: .none)], legacyRoot: root)

    let discussion = item(plan, "demo101/discussions/timestamped/001.md")
    #expect(discussion?.destination == nil)
    #expect(discussion?.status == .skipped("discussions aren't migrated: the discussion choice is none"))
    #expect(item(plan, "demo101/slides/discussions/01-intro-lab.pdf")?.destination == nil)
    #expect(item(plan, "demo101/timestamped/001.md")?.status == .ready)
    #expect(!plan.files.contains { $0.path.contains("/discussions/") })
}

@Test func summaryListsEveryItemWithItsSourceAndNewPath() throws {
    let root = try makeLegacyFolder(planFixture())
    defer { try? FileManager.default.removeItem(at: root) }
    let plan = try LibraryMigration.plan(courses: [demoMigration()], legacyRoot: root)

    let summary = plan.summary
    #expect(summary.hasPrefix("Lectern library migration · dry run · nothing is written"))
    #expect(summary.contains("DEMO 101 · Fall 2030 · folder demo101 · discussions: all"))
    #expect(summary.contains("[ready] lectures: demo101/001.md + demo101/timestamped/001.md -> fall-2030/demo101/lectures/01-graph-walks.md"))
    #expect(summary.contains("[skipped] lectures: demo101/004.md"))
    #expect(summary.contains("Outside the course folders (not migrated)"))
    #expect(summary.contains("Indexes: fall-2030/demo101/README.md, README.md"))
}

@Test func missingLegacyFolderThrows() {
    let missing = FileManager.default.temporaryDirectory.appending(path: "lectern-missing-\(UUID().uuidString)", directoryHint: .isDirectory)
    #expect(throws: MigrationError.missingSource(missing.path)) {
        try LibraryMigration.plan(courses: [demoMigration()], legacyRoot: missing)
    }
}
