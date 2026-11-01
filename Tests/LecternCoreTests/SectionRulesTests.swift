import Foundation
import Testing
@testable import LecternCore

/// The Detroit zone the section tests use.
private func detroit() throws -> TimeZone {
    try #require(TimeZone(identifier: "America/Detroit"))
}

/// A date at the given local time in Detroit.
private func detroitDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) throws -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try detroit()
    return try #require(calendar.date(
        from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
    ))
}

/// The `course` block of an `.expected.json` answer key, for its sections and choice flag.
private struct AnswerKey: Decodable {
    struct Course: Decodable {
        struct Section: Decodable {
            let section: String
            let kind: String
            let usual: String
        }
        let sections: [Section]
        let needsSectionChoice: Bool
    }
    let course: Course
}

/// A site page fixture's recordings as stored, with kind, section, and junk from the naming rules.
private func storedRecordings(_ page: String, courseCode: String) throws -> [Recording] {
    let raw = try sitePageRecordings("\(page).html")
    let named = RecordingNaming.name(
        courseCode: courseCode,
        term: "Fall 2026",
        recordings: raw,
        timeZone: try detroit()
    )
    return zip(raw, named).map { entry, name in
        Recording(
            id: entry.id,
            playerKey: "FAKE-PLAYER-KEY",
            courseID: 1,
            rawTitle: entry.title,
            fileUnder: entry.fileUnder,
            start: entry.start,
            duration: 3_600,
            kind: name.kind,
            section: name.section,
            isJunk: name.isJunk
        )
    }
}

/// A site page fixture's recordings with names from the naming rules.
private func namedRecordings(_ page: String, courseCode: String) throws -> [NamedRecording] {
    RecordingNaming.name(
        courseCode: courseCode,
        term: "Fall 2026",
        recordings: try sitePageRecordings("\(page).html"),
        timeZone: try detroit()
    )
}

/// A discussion meeting in a section, starting at the given time.
private func meeting(_ id: Int, section: String?, start: Date, isJunk: Bool = false) -> Recording {
    Recording(
        id: id,
        playerKey: "FAKE-PLAYER-KEY",
        courseID: 1,
        rawTitle: "Example",
        start: start,
        duration: 3_600,
        kind: .discussion,
        section: section,
        isJunk: isJunk
    )
}

/// A section's usual meeting in the answer key's `usual` form, such as `Fri 12:29 PM`.
private func usualLabel(_ section: CourseSection) -> String {
    guard !section.usualWeekdays.isEmpty, let start = section.usualStart else { return "unknown" }
    let days = section.usualWeekdays.map { String($0.rawValue.prefix(3)).capitalized }.joined(separator: "/")
    let hour = start.hour % 12 == 0 ? 12 : start.hour % 12
    let minute = String(format: "%02d", start.minute)
    return "\(days) \(hour):\(minute) \(start.hour < 12 ? "AM" : "PM")"
}

/// Checks a site page's sections and choice flag against its answer key.
private func expectSections(page: String, courseCode: String) throws {
    let key = try JSONDecoder().decode(
        AnswerKey.self, from: Data(contentsOf: fixtureURL("\(page).expected.json"))
    )
    let sections = SectionRules.sections(in: try storedRecordings(page, courseCode: courseCode))
    let expected = key.course.sections.map { "\($0.section) \($0.kind) \($0.usual)" }
    #expect(sections.map { "\($0.number) \($0.kind.rawValue) \(usualLabel($0))" } == expected)
    #expect(SectionRules.needsSectionChoice(sections) == key.course.needsSectionChoice)
}

@Test func sitePage101SectionsMatchAnswerKey() throws {
    try expectSections(page: "site-page-101", courseCode: "TEST 101")
}

@Test func sitePage202SectionsMatchAnswerKey() throws {
    try expectSections(page: "site-page-202", courseCode: "TEST 202")
}

@Test func usualWeekdayAndStartAreTheMostCommon() throws {
    let recordings = [
        meeting(1, section: "012", start: try detroitDate(2026, 9, 4, 12, 30)),
        meeting(2, section: "012", start: try detroitDate(2026, 9, 11, 12, 30)),
        // A Thursday makeup does not change the usual Friday.
        meeting(3, section: "012", start: try detroitDate(2026, 9, 17, 12, 30)),
        // Junk and recordings without a section don't count.
        meeting(4, section: "012", start: try detroitDate(2026, 9, 18, 9, 0), isJunk: true),
        meeting(5, section: nil, start: try detroitDate(2026, 9, 18, 9, 0)),
    ]
    let sections = SectionRules.sections(in: recordings)
    #expect(sections == [CourseSection(number: "012", usualWeekdays: [.friday], usualStart: ClockTime(hour: 12, minute: 30))])
}

@Test func tiedStartGoesToTheEarlierMeeting() throws {
    // Listed out of order: the 13:30 meeting is earlier and wins the tie.
    let recordings = [
        meeting(1, section: "013", start: try detroitDate(2026, 9, 11, 12, 30)),
        meeting(2, section: "013", start: try detroitDate(2026, 9, 4, 13, 30)),
    ]
    let sections = SectionRules.sections(in: recordings)
    #expect(sections.first?.usualStart == ClockTime(hour: 13, minute: 30))
}

@Test func choiceAllShowsEveryDiscussionButNoJunk() throws {
    // Junk lecture 8 and junk discussion 3 are dropped.
    let shown = SectionRules.visibleRecordings(
        try namedRecordings("site-page-101", courseCode: "TEST 101"), choice: .all
    )
    #expect(shown.map(\.id).sorted() == [1, 2, 4, 5, 6, 7, 9])
}

@Test func choiceNoneShowsLecturesOnly() throws {
    let shown = SectionRules.visibleRecordings(
        try namedRecordings("site-page-101", courseCode: "TEST 101"), choice: .none
    )
    #expect(shown.map(\.id).sorted() == [1, 2, 4, 6, 9])
}

@Test func choiceSectionShowsThatSectionsDiscussions() throws {
    let page202 = try namedRecordings("site-page-202", courseCode: "TEST 202")
    let section011 = SectionRules.visibleRecordings(page202, choice: .section("011"))
    #expect(section011.map(\.id).sorted() == [100, 101, 102, 106, 107, 108, 112, 113, 114])
    let section012 = SectionRules.visibleRecordings(page202, choice: .section("012"))
    #expect(section012.map(\.id).sorted() == [100, 101, 103, 106, 107, 109, 112, 113, 115])
    // A section that is not in the course shows no discussions.
    let section099 = SectionRules.visibleRecordings(page202, choice: .section("099"))
    #expect(section099.allSatisfy { $0.kind == .lecture })
}

@Test func choiceAllCountsDiscussionsWithoutASection() {
    let recording = NamedRecording(id: 900, kind: .discussion)
    #expect(SectionRules.visibleRecordings([recording], choice: .all).map(\.id) == [900])
    #expect(SectionRules.visibleRecordings([recording], choice: .section("011")).isEmpty)
}

@Test func newSectionsAreThoseNotOfferedBefore() {
    let offered = [CourseSection(number: "011"), CourseSection(number: "012")]
    let current = ["011", "012", "013", "016"].map { CourseSection(number: $0) }
    #expect(SectionRules.newSections(current, offered: offered).map(\.number) == ["013", "016"])
    #expect(SectionRules.newSections(current, offered: []).count == 4)
    #expect(SectionRules.newSections(offered, offered: current).isEmpty)
    // A lecture section never prompts for a discussion choice.
    let lecture = CourseSection(number: "001", kind: .lecture)
    #expect(SectionRules.newSections([lecture], offered: []).isEmpty)
    #expect(!SectionRules.needsSectionChoice([lecture, CourseSection(number: "012")]))
}
