import Foundation
import LecternCore
@testable import LecternLibrary

// Helpers for the local database tests. Every value here is made up.

/// An in-memory database with DEMO 101 saved as course 1.
func seededDatabase() throws -> LocalDatabase {
    let database = try LocalDatabase.inMemory()
    try database.upsertCourse(demoCourse())
    return database
}

/// A made-up recording with the given id and start, in course 1 unless told otherwise.
func fakeRecording(
    id: Int,
    start: Date,
    courseID: Int = 1,
    kind: RecordingKind = .lecture,
    section: String? = nil,
    isHidden: Bool = false,
    transcriptState: TranscriptState = .none
) -> Recording {
    Recording(
        id: id,
        playerKey: "fake-player-\(id)",
        courseID: courseID,
        rawTitle: "Fake lecture \(id)",
        fileUnder: "Lecture - \(id)",
        start: start,
        duration: 3600.5,
        kind: kind,
        section: section,
        isJunk: false,
        isHidden: isHidden,
        number: id,
        topic: "Fake topic",
        captionStatus: "ready",
        transcriptState: transcriptState
    )
}

/// Runs `body` with a new empty folder in the temporary directory, then removes the folder.
func withTemporaryFolder<Result>(_ body: (URL) throws -> Result) throws -> Result {
    let folder = FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    return try body(folder)
}
