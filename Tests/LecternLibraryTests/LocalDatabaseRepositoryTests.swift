import Foundation
import LecternCore
import Testing
@testable import LecternLibrary

@Test func upsertedCourseRoundTripsWithSections() throws {
    let database = try LocalDatabase.inMemory()
    var course = demoCourse()
    course.sections = [
        CourseSection(number: "012", kind: .discussion, usualWeekdays: [.tuesday], usualStart: ClockTime(hour: 13, minute: 30)),
    ]
    try database.upsertCourse(course)
    #expect(try database.courses() == [course])
}

@Test func upsertingCourseKeepsItsSettings() throws {
    let database = try seededDatabase()
    try database.setCourseSettings(
        CourseSettings(discussionChoice: .section("012"), slideFolderID: "fake-folder-id"),
        courseID: 1
    )

    var renamed = demoCourse()
    renamed.term = "Winter 2031"
    try database.upsertCourse(renamed)

    var expected = renamed
    expected.discussionChoice = .section("012")
    expected.slideFolderID = "fake-folder-id"
    #expect(try database.courses() == [expected])
}

@Test func courseSettingsDefaultUntilSaved() throws {
    let database = try seededDatabase()
    #expect(try database.courseSettings(courseID: 1) == CourseSettings())

    try database.setCourseSettings(
        CourseSettings(discussionChoice: .section("012"), slideFolderID: "fake-folder-id"),
        courseID: 1
    )
    #expect(try database.courseSettings(courseID: 1)
        == CourseSettings(discussionChoice: .section("012"), slideFolderID: "fake-folder-id"))

    try database.setCourseSettings(CourseSettings(discussionChoice: .none), courseID: 1)
    #expect(try database.courseSettings(courseID: 1) == CourseSettings(discussionChoice: .none))
}

@Test func recordingsListByCourseEarliestFirst() throws {
    let database = try seededDatabase()
    var other = demoCourse()
    other.id = 2
    other.code = "OTHER 202"
    other.slug = "other202"
    try database.upsertCourse(other)

    try database.upsertRecordings([
        fakeRecording(id: 2, start: detroit(2030, 9, 17, hour: 9), kind: .discussion, section: "012"),
        fakeRecording(id: 1, start: detroit(2030, 9, 15, hour: 13)),
        fakeRecording(id: 3, start: detroit(2030, 9, 15, hour: 14), courseID: 2),
    ])

    let listed = try database.recordings(courseID: 1)
    #expect(listed.map(\.id) == [1, 2])
    #expect(listed.last == fakeRecording(id: 2, start: detroit(2030, 9, 17, hour: 9), kind: .discussion, section: "012"))
    #expect(try database.recordings(courseID: 2).map(\.id) == [3])
}

@Test func upsertKeepsOwnedStateOfExistingRecordings() throws {
    let database = try seededDatabase()
    try database.upsertRecordings([fakeRecording(id: 1, start: detroit(2030, 9, 15, hour: 13))])
    try database.setTranscriptState(.final, recordingID: 1)
    try database.setHidden(true, recordingID: 1)
    try database.setRenameOverride("Owner name", recordingID: 1)

    // A Leccap refresh changes its own fields and sends default local state, which must not win.
    var refreshed = fakeRecording(id: 1, start: detroit(2030, 9, 15, hour: 13))
    refreshed.rawTitle = "Fake lecture, retitled"
    refreshed.captionStatus = "processing"
    try database.upsertRecordings([refreshed])

    let rows = try database.recordings(courseID: 1)
    #expect(rows.count == 1)
    let row = try #require(rows.first)
    #expect(row.rawTitle == "Fake lecture, retitled")
    #expect(row.captionStatus == "processing")
    #expect(row.transcriptState == .final)
    #expect(row.isHidden)
    #expect(row.renameOverride == "Owner name")
}

@Test func renameCanBeCleared() throws {
    let database = try seededDatabase()
    try database.upsertRecordings([fakeRecording(id: 1, start: detroit(2030, 9, 15, hour: 13))])
    try database.setRenameOverride("Owner name", recordingID: 1)
    try database.setRenameOverride(nil, recordingID: 1)
    #expect(try database.recordings(courseID: 1).first?.renameOverride == nil)
}

@Test func ownerSettersRejectUnknownRecordings() throws {
    let database = try seededDatabase()
    #expect(throws: LocalDatabaseError.unknownRecording(id: 99)) {
        try database.setTranscriptState(.final, recordingID: 99)
    }
    #expect(throws: LocalDatabaseError.unknownRecording(id: 99)) {
        try database.setHidden(true, recordingID: 99)
    }
    #expect(throws: LocalDatabaseError.unknownRecording(id: 99)) {
        try database.setRenameOverride("Owner name", recordingID: 99)
    }
    #expect(throws: LocalDatabaseError.unknownRecording(id: 99)) {
        try database.cachePlaybackInfo(samplePlaybackInfo(), recordingID: 99)
    }
}

@Test func playbackInfoIsCachedAsJSON() throws {
    let database = try seededDatabase()
    try database.upsertRecordings([fakeRecording(id: 1, start: detroit(2030, 9, 15, hour: 13))])
    #expect(try database.cachedPlaybackInfo(recordingID: 1) == nil)

    let info = samplePlaybackInfo()
    try database.cachePlaybackInfo(info, recordingID: 1)
    #expect(try database.cachedPlaybackInfo(recordingID: 1) == info)

    var replaced = info
    replaced.captions = []
    try database.cachePlaybackInfo(replaced, recordingID: 1)
    #expect(try database.cachedPlaybackInfo(recordingID: 1) == replaced)
}

/// Made-up playback data with every optional part filled in.
private func samplePlaybackInfo() -> PlaybackInfo {
    PlaybackInfo(
        mp4URL: URL(string: "https://fake.example/video/fake-1.mp4")!,
        frameSize: Size(width: 1920, height: 1080),
        videoRect: Rect(x: 0, y: 0, w: 1440, h: 1080),
        slidesRect: Rect(x: 1440, y: 0, w: 480, h: 1080),
        slideTimes: [SlideTime(number: 1, seconds: 0), SlideTime(number: 2, seconds: 312.5)],
        whiteboard: [WhiteboardImage(file: "fake-0.jpg", seconds: 40)],
        whiteboardFolder: URL(string: "https://fake.example/whiteboard/"),
        captions: [Caption(start: 0, end: 4.2, text: "Fake caption text.")]
    )
}
