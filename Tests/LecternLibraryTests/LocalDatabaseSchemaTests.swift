import GRDB
import LecternCore
import Testing
@testable import LecternLibrary

@Test func freshDatabaseHasEveryTable() throws {
    let database = try LocalDatabase.inMemory()
    let tables = try database.queue.read { db in
        try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'table'")
    }
    #expect(Set(tables).isSuperset(of: ["courses", "recordings", "settings", "renames", "playback_cache", "jobs"]))
}

@Test func jobsAreUniqueByKindAndKey() throws {
    let database = try LocalDatabase.inMemory()
    try database.queue.write { db in
        try insertJob(db, kind: "resolve", key: "fake-1")
        try insertJob(db, kind: "resolve", key: "fake-2")
        try insertJob(db, kind: "fetchAudio", key: "fake-1")
    }
    #expect(throws: DatabaseError.self) {
        try database.queue.write { db in
            try insertJob(db, kind: "resolve", key: "fake-1")
        }
    }
    let count = try database.queue.read { db in
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM jobs")
    }
    #expect(count == 3)
}

@Test func newJobStartsWithNoAttemptsAndNoError() throws {
    let database = try LocalDatabase.inMemory()
    try database.queue.write { db in
        try insertJob(db, kind: "discover", key: "fake-course")
    }
    let row = try database.queue.read { db in
        try Row.fetchOne(db, sql: "SELECT attempts, lastError FROM jobs WHERE kind = 'discover'")
    }
    #expect(row?["attempts"] == 0)
    #expect(row?["lastError"] == nil as String?)
}

@Test func fileDatabaseKeepsDataAfterReopening() throws {
    try withTemporaryFolder { folder in
        let path = folder.appending(path: "nested/lectern.sqlite").path()
        do {
            let database = try LocalDatabase(path: path)
            try database.upsertCourse(demoCourse())
            try database.setCourseSettings(
                CourseSettings(discussionChoice: .section("012"), slideFolderID: "fake-folder-id"),
                courseID: 1
            )
            try database.upsertRecordings([fakeRecording(id: 1, start: detroit(2030, 9, 15, hour: 13))])
            try database.setTranscriptState(.temporary, recordingID: 1)
        }

        let reopened = try LocalDatabase(path: path)
        var expectedCourse = demoCourse()
        expectedCourse.discussionChoice = .section("012")
        expectedCourse.slideFolderID = "fake-folder-id"
        #expect(try reopened.courses() == [expectedCourse])
        #expect(try reopened.recordings(courseID: 1) == [
            fakeRecording(id: 1, start: detroit(2030, 9, 15, hour: 13), transcriptState: .temporary),
        ])
    }
}

/// Inserts a queued job row with a made-up next run time.
private func insertJob(_ db: Database, kind: String, key: String) throws {
    try db.execute(sql: """
        INSERT INTO jobs (kind, "key", state, nextRunAt) VALUES (?, ?, 'queued', ?)
        """, arguments: [kind, key, detroit(2030, 9, 15, hour: 9)])
}
