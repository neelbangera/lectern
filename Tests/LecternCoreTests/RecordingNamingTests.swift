import Foundation
import Testing
@testable import LecternCore

/// Path of a file in `Tests/Fixtures`, found from this file's location.
private func fixtureURL(_ name: String) -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures")
        .appendingPathComponent(name)
}

/// The Detroit zone the naming tests use.
private func detroit() throws -> TimeZone {
    try #require(TimeZone(identifier: "America/Detroit"))
}

/// One entry of the `var recordings = [...]` script in a Leccap site page fixture.
private struct SitePageEntry: Decodable {
    let id: Int
    let title: String
    let timestamp: Int
    let fileUnder: String?
}

/// Reads a site page fixture's recordings as raw recordings, without the parsing card.
private func sitePageRecordings(_ name: String) throws -> [RawRecording] {
    let html = try String(contentsOf: fixtureURL(name), encoding: .utf8)
    let start = try #require(html.range(of: "var recordings = "))
    let end = try #require(html.range(of: "];", range: start.upperBound..<html.endIndex))
    // Keep the array and drop the trailing semicolon.
    let json = String(html[start.upperBound..<end.upperBound].dropLast())
    let entries = try JSONDecoder().decode([SitePageEntry].self, from: Data(json.utf8))
    return entries.map {
        RawRecording(
            id: $0.id,
            title: $0.title,
            start: Date(timeIntervalSince1970: TimeInterval($0.timestamp)),
            fileUnder: $0.fileUnder
        )
    }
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
