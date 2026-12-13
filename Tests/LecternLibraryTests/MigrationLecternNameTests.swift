import Foundation
import LecternCore
import Testing
@testable import LecternLibrary

// Old transcripts that match a recording Lectern knows take Lectern's name, so the import and later publishes never file one lecture twice.

/// A lecture recording of the demo course with Lectern's `number` and `topic`.
private func lecture(id: Int, number: Int, topic: String?, state: TranscriptState = .none, rename: String? = nil) -> Recording {
    var recording = fakeRecording(id: id, start: detroit(2030, 9, 3, hour: 10, minute: 0), transcriptState: state)
    recording.number = number
    recording.topic = topic
    recording.renameOverride = rename
    return recording
}

/// Plans the demo folder against `recordings`.
private func plan(_ recordings: [Recording], discussions: DiscussionChoice = .all) throws -> MigrationPlan {
    let root = try makeLegacyFolder(planFixture())
    defer { try? FileManager.default.removeItem(at: root) }
    return try LibraryMigration.plan(courses: [demoMigration(discussions: discussions)], legacyRoot: root, recordings: recordings)
}

private func item(_ plan: MigrationPlan, _ source: String) -> MigrationItem? {
    plan.items.first { $0.sources.contains(source) }
}

@Test func aMatchedLectureTakesLecternsTopicInsteadOfTheSlideName() throws {
    let plan = try plan([lecture(id: 1, number: 1, topic: "Walking Graphs")])

    #expect(item(plan, "demo101/timestamped/001.md")?.destination == "fall-2030/demo101/lectures/01-walking-graphs.md")
    #expect(plan.files.contains { $0.path == "fall-2030/demo101/lectures/01-walking-graphs.md" })
    #expect(!plan.files.contains { $0.path == "fall-2030/demo101/lectures/01-graph-walks.md" })
}

@Test func aMatchedLectureWithNoTopicIsUntitledLikeLectern() throws {
    let plan = try plan([lecture(id: 1, number: 1, topic: nil)])

    #expect(item(plan, "demo101/timestamped/001.md")?.destination == "fall-2030/demo101/lectures/01-untitled.md")
}

@Test func theOwnersRenameWins() throws {
    let plan = try plan([lecture(id: 1, number: 1, topic: "Walking Graphs", rename: "Graphs Day One")])

    #expect(item(plan, "demo101/timestamped/001.md")?.destination == "fall-2030/demo101/lectures/01-graphs-day-one.md")
}

@Test func aLectureLecternAlreadyHasFinalIsLeftToLecternAndItsDeckStillMigrates() throws {
    let plan = try plan([lecture(id: 1, number: 1, topic: "Walking Graphs", state: .final)])

    #expect(item(plan, "demo101/timestamped/001.md")?.destination == nil)
    #expect(item(plan, "demo101/timestamped/001.md")?.status == .skipped("Lectern publishes its own transcript of this recording, under Lectern's name"))
    #expect(!plan.files.contains { $0.path.hasPrefix("fall-2030/demo101/lectures/01-") })
    #expect(item(plan, "demo101/slides/001-graph-walks.pdf")?.status == .ready)
}

@Test func aLectureHiddenInLecternIsSkipped() throws {
    var hidden = lecture(id: 1, number: 1, topic: "Walking Graphs")
    hidden.isHidden = true
    let plan = try plan([hidden])

    #expect(item(plan, "demo101/timestamped/001.md")?.status == .skipped("hidden in Lectern"))
}

@Test func aMatchedDiscussionTakesLecternsNumberAndTopic() throws {
    var recording = fakeRecording(id: 7, start: detroit(2030, 9, 3, hour: 12, minute: 0), kind: .discussion, section: "012")
    recording.number = 2
    recording.topic = nil
    let plan = try plan([recording], discussions: .section("012"))

    #expect(item(plan, "demo101/discussions/timestamped/001.md")?.destination == "fall-2030/demo101/discussions/012/02-untitled.md")
}

@Test func anUnmatchedLectureKeepsTheSlideName() throws {
    let plan = try plan([])

    #expect(item(plan, "demo101/timestamped/001.md")?.destination == "fall-2030/demo101/lectures/01-graph-walks.md")
}
