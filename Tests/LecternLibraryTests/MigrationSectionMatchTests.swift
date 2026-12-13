import Foundation
import LecternCore
import Testing
@testable import LecternLibrary

/// A discussion recording on 2030-09-03 (the fixture's discussion day) at `hour` in Detroit, of section `section` in course `courseID`.
private func sectionRecording(id: Int, day: Int = 3, hour: Int = 12, minute: Int = 0, courseID: Int = 1, kind: RecordingKind = .discussion, section: String? = "012") -> Recording {
    fakeRecording(id: id, start: detroit(2030, 9, day, hour: hour, minute: minute), courseID: courseID, kind: kind, section: section)
}

/// Plans the demo folder with its discussion filed under section 012, matched against `recordings`.
private func sectionPlan(_ recordings: [Recording]) throws -> MigrationPlan {
    let root = try makeLegacyFolder(planFixture())
    defer { try? FileManager.default.removeItem(at: root) }
    return try LibraryMigration.plan(courses: [demoMigration(discussions: .section("012"))], legacyRoot: root, recordings: recordings)
}

/// The item for the fixture's discussion.
private func discussion(_ plan: MigrationPlan) -> MigrationItem? {
    plan.items.first { $0.sources.contains("demo101/discussions/timestamped/001.md") }
}

private let noMatch = MigrationStatus.unmatched("no recording of section 012 on 2030-09-03 to match by date")

@Test func oneMatchingSectionRecordingFilesTheDiscussionReady() throws {
    let plan = try sectionPlan([sectionRecording(id: 1)])

    // The match gives the file Lectern's name for the recording.
    #expect(discussion(plan)?.destination == "fall-2030/demo101/discussions/012/01-fake-topic.md")
    #expect(discussion(plan)?.status == .ready)
}

@Test func noMatchingRecordingIsUnmatchedAndStillPlanned() throws {
    let plan = try sectionPlan([])

    #expect(discussion(plan)?.destination == "fall-2030/demo101/discussions/012/01-intro-lab.md")
    #expect(discussion(plan)?.status == noMatch)
}

@Test func twoMatchingRecordingsAreUnmatchedAndNeverGuessed() throws {
    let plan = try sectionPlan([sectionRecording(id: 1, hour: 10), sectionRecording(id: 2, hour: 14)])

    #expect(discussion(plan)?.destination == "fall-2030/demo101/discussions/012/01-intro-lab.md")
    #expect(discussion(plan)?.status == .unmatched("2 recordings of section 012 on 2030-09-03, so the date doesn't pick one"))
}

@Test func junkRecordingsDoNotCountAsMatches() throws {
    var junk = sectionRecording(id: 1, hour: 10)
    junk.isJunk = true

    let junkOnly = try sectionPlan([junk])
    #expect(discussion(junkOnly)?.status == noMatch)

    let junkAndReal = try sectionPlan([junk, sectionRecording(id: 2, hour: 14)])
    #expect(discussion(junkAndReal)?.status == .ready)
}

@Test func hiddenRecordingStillMatchesAndIsSkipped() throws {
    var hidden = sectionRecording(id: 1)
    hidden.isHidden = true

    let plan = try sectionPlan([hidden])
    #expect(discussion(plan)?.status == .skipped("hidden in Lectern"))
}

@Test func otherCoursesWrongSectionsAndLectureRecordingsAreIgnored() throws {
    let plan = try sectionPlan([
        sectionRecording(id: 1, courseID: 2),
        sectionRecording(id: 2, section: "013"),
        sectionRecording(id: 3, kind: .lecture),
    ])

    #expect(discussion(plan)?.status == noMatch)
}

@Test func matchingUsesTheDetroitCalendarDay() throws {
    // 23:30 in Detroit is already the next day in UTC, so a UTC day would miss it.
    let late = try sectionPlan([sectionRecording(id: 1, hour: 23, minute: 30)])
    #expect(discussion(late)?.status == .ready)

    let nextDay = try sectionPlan([sectionRecording(id: 2, day: 4)])
    #expect(discussion(nextDay)?.status == noMatch)
}

@Test func summaryShowsWhyAnUnmatchedDiscussionIsNotReady() throws {
    let summary = try sectionPlan([]).summary

    #expect(summary.contains("[unmatched] discussions: demo101/discussions/001.md + demo101/discussions/timestamped/001.md -> fall-2030/demo101/discussions/012/01-intro-lab.md"))
    #expect(summary.contains("why: no recording of section 012 on 2030-09-03 to match by date"))
}
