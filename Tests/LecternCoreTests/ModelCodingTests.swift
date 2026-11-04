import Foundation
import Testing
@testable import LecternCore

/// Encodes a value to JSON and decodes it back.
private func roundTrip<Value: Codable>(_ value: Value) throws -> Value {
    let data = try JSONEncoder().encode(value)
    return try JSONDecoder().decode(Value.self, from: data)
}

/// A date at the given local time in Detroit, the zone the timestamp tests use.
private func detroitDate(
    _ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int
) throws -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Detroit"))
    return try #require(calendar.date(
        from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
    ))
}

@Test func rectAndSizeRoundTrip() throws {
    let rect = Rect(x: 1, y: 2.5, w: 3, h: 4)
    #expect(try roundTrip(rect) == rect)
    let size = Size(width: 1920, height: 800)
    #expect(try roundTrip(size) == size)
}

@Test func courseRoundTrips() throws {
    let course = Course(
        id: 100_002,
        code: "TEST 202",
        slug: "test202",
        term: "Fall 2026",
        termSlug: "fall-2026",
        sitekey: "testsitekey0000002",
        isFollowed: true,
        discussionChoice: .section("011"),
        slideFolderID: "FAKE-DRIVE-FOLDER",
        sections: [
            CourseSection(
                number: "011",
                usualWeekdays: [.friday],
                usualStart: ClockTime(hour: 12, minute: 30)
            ),
            CourseSection(number: "012"),
        ]
    )
    #expect(try roundTrip(course) == course)
}

@Test(arguments: [DiscussionChoice.all, .none, .section("012")])
func discussionChoiceRoundTrips(_ choice: DiscussionChoice) throws {
    #expect(try roundTrip(choice) == choice)
}

@Test func discussionChoiceEncodesAsOneString() throws {
    let encoder = JSONEncoder()
    #expect(try encoder.encode(DiscussionChoice.all) == Data("\"all\"".utf8))
    #expect(try encoder.encode(DiscussionChoice.none) == Data("\"none\"".utf8))
    #expect(try encoder.encode(DiscussionChoice.section("012")) == Data("\"012\"".utf8))
    #expect(try JSONDecoder().decode(DiscussionChoice.self, from: Data("\"none\"".utf8)) == .none)
}

@Test func recordingRoundTrips() throws {
    let recording = Recording(
        id: 900_002,
        playerKey: "GhIjKl",
        courseID: 100_002,
        rawTitle: "Lecture - 001 Example topic",
        fileUnder: "Lecture - 001",
        start: try detroitDate(2026, 9, 15, 12, 30),
        duration: 4_800.5,
        kind: .lecture,
        section: nil,
        isJunk: false,
        isHidden: true,
        number: 1,
        topic: "Example topic",
        renameOverride: "Owner's name",
        captionStatus: "ready",
        transcriptState: .temporary
    )
    #expect(try roundTrip(recording) == recording)
}

@Test(arguments: [RecordingKind.lecture, .discussion])
func recordingKindRoundTrips(_ kind: RecordingKind) throws {
    #expect(try roundTrip(kind) == kind)
}

@Test(arguments: [TranscriptState.none, .temporary, .final])
func transcriptStateRoundTrips(_ state: TranscriptState) throws {
    #expect(try roundTrip(state) == state)
}

@Test func playbackInfoRoundTrips() throws {
    let info = PlaybackInfo(
        mp4URL: URL(string: "https://media.example.invalid/fake/recording.mp4")!,
        frameSize: Size(width: 1920, height: 800),
        videoRect: Rect(x: 0, y: 0, w: 640, h: 480),
        slidesRect: Rect(x: 640, y: 0, w: 1280, h: 800),
        slideTimes: [SlideTime(number: 0, seconds: 0), SlideTime(number: 1, seconds: 33)],
        whiteboard: [
            WhiteboardImage(file: "a1-0.jpg", seconds: 0),
            WhiteboardImage(file: "a1-1.jpg", seconds: 5),
        ],
        whiteboardFolder: URL(string: "https://media.example.invalid/fake/whiteboard/")!,
        showWhiteboard: true,
        captions: [Caption(start: 0, end: 2.1, text: "Example caption.")]
    )
    #expect(try roundTrip(info) == info)
}

@Test func playbackInfoWithoutWhiteboardRoundTrips() throws {
    let info = PlaybackInfo(
        mp4URL: URL(string: "https://media.example.invalid/fake/recording.mp4")!,
        frameSize: Size(width: 1920, height: 800)
    )
    #expect(try roundTrip(info) == info)
}

@Test func playbackInfoCachedBeforeShowWhiteboardReadsAsHidden() throws {
    let info = PlaybackInfo(
        mp4URL: URL(string: "https://media.example.invalid/fake/recording.mp4")!,
        frameSize: Size(width: 1920, height: 800),
        showWhiteboard: true
    )
    // The cache rows written before this field had no key for it.
    var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(info)) as? [String: Any])
    object["showWhiteboard"] = nil
    let cached = try JSONDecoder().decode(PlaybackInfo.self, from: JSONSerialization.data(withJSONObject: object))
    var expected = info
    expected.showWhiteboard = false
    #expect(cached == expected)
}

@Test func transcriptSegmentRoundTrips() throws {
    let segment = TranscriptSegment(
        start: 30,
        end: 32.5,
        text: "Okay, let's get started.",
        source: .parakeet,
        changes: ["Fixed capitalization"]
    )
    #expect(try roundTrip(segment) == segment)
}

@Test(arguments: [TranscriptSource.leccap, .parakeet])
func transcriptSourceRoundTrips(_ source: TranscriptSource) throws {
    #expect(try roundTrip(source) == source)
}

@Test func slideDeckRoundTrips() throws {
    let deck = SlideDeck(
        driveFileID: "FAKE-DRIVE-FILE",
        modifiedTime: try detroitDate(2026, 9, 14, 9, 0),
        lectures: 7...8,
        pdfPath: "slides/07-08-example.pdf",
        textPath: "slides/07-08-example.txt",
        topic: "Example topic"
    )
    #expect(try roundTrip(deck) == deck)
}
