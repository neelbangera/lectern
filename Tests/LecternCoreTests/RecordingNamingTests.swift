import Foundation
import Testing
@testable import LecternCore

/// The Detroit zone the naming tests use.
private func detroit() throws -> TimeZone {
    try #require(TimeZone(identifier: "America/Detroit"))
}

/// One recording's expected names, in the shape the `.expected.json` answer keys use.
private struct ExpectedRow: Codable, Equatable {
    let id: Int
    let kind: String
    let section: String?
    let junk: Bool
    let number: Int?
    let topic: String?
    let instructor: String?
    let displayName: String?
    let libraryId: String?
}

/// An `.expected.json` answer key. Its course `sections` and `needsSectionChoice` belong to a later card.
private struct AnswerKey: Decodable {
    struct Course: Decodable {
        let code: String
        let slug: String
        let term: String
        let termSlug: String
    }
    let course: Course
    let recordings: [ExpectedRow]
}

private extension ExpectedRow {
    /// The row a naming result produces, in the answer key's shape.
    init(_ named: NamedRecording) {
        self.init(
            id: named.id,
            kind: named.kind.rawValue,
            section: named.section,
            junk: named.isJunk,
            number: named.number,
            topic: named.topic,
            instructor: named.instructor,
            displayName: named.displayName,
            libraryId: named.libraryID
        )
    }
}

/// Names a site page fixture and checks every row against its answer key.
private func expectNames(match page: String) throws {
    let key = try JSONDecoder().decode(
        AnswerKey.self, from: Data(contentsOf: fixtureURL("\(page).expected.json"))
    )
    let raw = try sitePageRecordings("\(page).html")
    let named = RecordingNaming.name(
        courseCode: key.course.code,
        term: key.course.term,
        recordings: raw,
        timeZone: try detroit()
    )
    #expect(RecordingNaming.courseSlug(code: key.course.code) == key.course.slug)
    #expect(RecordingNaming.termSlug(term: key.course.term) == key.course.termSlug)
    #expect(named.map { ExpectedRow($0) } == key.recordings)
}

/// The named recording with the given id.
private func recording(_ id: Int, in named: [NamedRecording]) throws -> NamedRecording {
    try #require(named.first(where: { $0.id == id }))
}

@Test func sitePage101MatchesAnswerKey() throws {
    try expectNames(match: "site-page-101")
}

@Test func sitePage202MatchesAnswerKey() throws {
    try expectNames(match: "site-page-202")
}

@Test func deckTopicReplacesUntitledLectureOnly() throws {
    let named = RecordingNaming.name(
        courseCode: "TEST 101",
        term: "Fall 2026",
        recordings: try sitePageRecordings("site-page-101.html"),
        deckTopics: [1: "Deck one", 4: "Joins"],
        timeZone: try detroit()
    )
    // Lecture 04 has no title topic, so the deck's topic replaces Untitled.
    let lecture4 = try recording(6, in: named)
    #expect(lecture4.topic == "Joins")
    #expect(lecture4.displayName == "TEST 101 · Lecture 04 · Joins")
    // A title topic beats the deck's topic for the same number.
    #expect(try recording(1, in: named).topic == "Intro")
    // Decks cover lectures only, so Discussion 01 stays Untitled even though its number is 1.
    #expect(try recording(5, in: named).topic == "Untitled")
}

@Test func renameOverridesDisplayNameOnly() throws {
    let named = RecordingNaming.name(
        courseCode: "TEST 101",
        term: "Fall 2026",
        recordings: try sitePageRecordings("site-page-101.html"),
        renames: [9: "Hashing and buckets"],
        timeZone: try detroit()
    )
    let renamed = try recording(9, in: named)
    #expect(renamed.displayName == "Hashing and buckets")
    #expect(renamed.topic == "Hash-based Indexing")
    #expect(renamed.libraryID == "test101/fall-2026/lecture/005")
}

@Test func subtitlesUseTheCourseTimeZone() throws {
    let named = RecordingNaming.name(
        courseCode: "TEST 101",
        term: "Fall 2026",
        recordings: try sitePageRecordings("site-page-101.html"),
        timeZone: try detroit()
    )
    #expect(try recording(1, in: named).subtitle == "Tue Sep 1 · Exampleson")
    #expect(try recording(5, in: named).subtitle == "Fri Sep 11 · Section 012")
}

@Test(arguments: [
    (fileUnder: "Lecture - 001", kind: RecordingKind.lecture, section: "001"),
    (fileUnder: "Discussion - 012", kind: .discussion, section: "012"),
    (fileUnder: "TEST 202 001", kind: .lecture, section: "001"),
    (fileUnder: "TEST 202 009", kind: .lecture, section: "009"),
    (fileUnder: "TEST 202 010", kind: .discussion, section: "010"),
])
func fileUnderSetsKindAndSection(
    _ example: (fileUnder: String, kind: RecordingKind, section: String)
) {
    let named = RecordingNaming.name(
        courseCode: "TEST 202",
        term: "Fall 2026",
        recordings: [
            RawRecording(
                id: 1, title: "Intro", start: Date(timeIntervalSince1970: 0), fileUnder: example.fileUnder
            ),
        ]
    )
    #expect(named.first?.kind == example.kind)
    #expect(named.first?.section == example.section)
}

@Test func missingFileUnderFallsBackToTitleKind() {
    let named = RecordingNaming.name(
        courseCode: "TEST 101",
        term: "Fall 2026",
        recordings: [RawRecording(id: 1, title: "Discussion 1", start: Date(timeIntervalSince1970: 0))]
    )
    #expect(named.first?.kind == .discussion)
    #expect(named.first?.section == nil)
}

/// Names one course's recordings, each a day apart in the given order.
private func nameInOrder(_ titles: [(title: String, fileUnder: String)]) -> [NamedRecording] {
    RecordingNaming.name(
        courseCode: "TEST 101",
        term: "Fall 2026",
        recordings: titles.enumerated().map { index, row in
            RawRecording(id: index + 1, title: row.title, start: Date(timeIntervalSince1970: Double(index) * 86_400), fileUnder: row.fileUnder)
        }
    )
}

@Test func titledExtraDoesNotTakeALectureNumber() throws {
    let named = nameInOrder([
        ("13 Storage, Exampleson", "Lecture - 001"),
        ("Midterm Review Session(Lecture)", "Lecture - 001"),
        ("14 Tree Indexes, Exampleson", "Lecture - 001"),
        ("Lecture recorded on 11/3/2026", "Lecture - 001"),
    ])
    let extra = try recording(2, in: named)
    #expect(extra.number == nil)
    #expect(extra.libraryID == nil)
    #expect(extra.topic == "Midterm Review Session(Lecture)")
    #expect(extra.displayName == "TEST 101 · Midterm Review Session(Lecture)")
    #expect(try recording(3, in: named).number == 14)
    #expect(try recording(4, in: named).number == 15)
}

@Test func discussionTitleNumbersWin() throws {
    let named = nameInOrder([
        ("Discussion 5", "Discussion - 012"),
        ("Midterm Review Discussion", "Discussion - 012"),
        ("Discussion 6", "Discussion - 012"),
        ("Lecture recorded on 11/6/2026", "Discussion - 012"),
    ])
    #expect(try recording(1, in: named).displayName == "TEST 101 · Discussion 05 · Untitled")
    #expect(try recording(2, in: named).number == nil)
    #expect(try recording(3, in: named).number == 6)
    #expect(try recording(4, in: named).number == 7)
}

@Test func unnumberedCourseCountsTitlesInOrder() throws {
    let named = nameInOrder([
        ("Intro to Things, Exampleson", "Lecture - 001"),
        ("Lecture recorded on 9/3/2026", "Lecture - 001"),
        ("More Things", "Lecture - 001"),
    ])
    #expect(named.map(\.number) == [1, 2, 3])
    #expect(try recording(1, in: named).displayName == "TEST 101 · Lecture 01 · Intro to Things")
    #expect(try recording(1, in: named).instructor == "Exampleson")
    #expect(try recording(2, in: named).topic == "Untitled")
}

@Test func lectureWordNumberIsRead() throws {
    let named = nameInOrder([("Lecture: 5 Joins", "Lecture - 001")])
    #expect(try recording(1, in: named).number == 5)
    #expect(try recording(1, in: named).topic == "Joins")
}
