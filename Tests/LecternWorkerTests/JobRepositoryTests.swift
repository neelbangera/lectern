import Foundation
import LecternLibrary
import Testing
@testable import LecternWorker

@Test func enqueueDedupesByKindAndKeyInAnyState() throws {
    let database = try LocalDatabase.inMemory()
    let runAt = try detroit(2030, 9, 15, hour: 9)

    #expect(try database.enqueueJob(kind: "discover", key: "course-1", runAt: runAt))
    #expect(try !database.enqueueJob(kind: "discover", key: "course-1", runAt: runAt.addingTimeInterval(60)))
    #expect(try database.enqueueJob(kind: "discover", key: "course-2", runAt: runAt))
    #expect(try database.enqueueJob(kind: "resolve", key: "course-1", runAt: runAt))
    #expect(try database.job(kind: "discover", key: "course-1")?.nextRunAt == runAt)

    // A finished job still holds its (kind, key), so enqueueing it again does nothing.
    let job = try #require(try database.claimJob(kind: "discover", now: runAt))
    try database.finishJob(id: job.id)
    #expect(try !database.enqueueJob(kind: "discover", key: "course-1", runAt: runAt))
}

@Test func claimSkipsAKindWhileOneOfItsJobsRuns() throws {
    let database = try LocalDatabase.inMemory()
    let runAt = try detroit(2030, 9, 15, hour: 9)
    _ = try database.enqueueJob(kind: "discover", key: "course-1", runAt: runAt)
    _ = try database.enqueueJob(kind: "discover", key: "course-2", runAt: runAt)
    _ = try database.enqueueJob(kind: "resolve", key: "recording-1", runAt: runAt)

    let first = try #require(try database.claimJob(kind: "discover", now: runAt))
    #expect(first.key == "course-1")
    #expect(first.state == .running)
    #expect(try database.claimJob(kind: "discover", now: runAt) == nil)
    #expect(try database.claimJob(kind: "resolve", now: runAt)?.key == "recording-1")

    try database.finishJob(id: first.id)
    #expect(try database.claimJob(kind: "discover", now: runAt)?.key == "course-2")
}

@Test func claimIgnoresJobsNotYetDue() throws {
    let database = try LocalDatabase.inMemory()
    let runAt = try detroit(2030, 9, 15, hour: 9)
    _ = try database.enqueueJob(kind: "discover", key: "course-1", runAt: runAt.addingTimeInterval(60))

    #expect(try database.claimJob(kind: "discover", now: runAt) == nil)
    #expect(try database.dueJobKinds(now: runAt).isEmpty)
    #expect(try database.dueJobKinds(now: runAt.addingTimeInterval(60)) == ["discover"])
}

@Test func requeueOnlyTakesFinishedJobs() throws {
    let database = try LocalDatabase.inMemory()
    let runAt = try detroit(2030, 9, 15, hour: 9)
    _ = try database.enqueueJob(kind: "discover", key: "course-1", runAt: runAt)
    #expect(try !database.requeueJob(kind: "discover", key: "course-1", runAt: runAt))

    let job = try #require(try database.claimJob(kind: "discover", now: runAt))
    #expect(try !database.requeueJob(kind: "discover", key: "course-1", runAt: runAt))

    try database.failJob(id: job.id, message: "Fake failure", retryAt: nil)
    #expect(try database.job(kind: "discover", key: "course-1")?.state == .failed)
    #expect(try database.requeueJob(kind: "discover", key: "course-1", runAt: runAt))

    let requeued = try #require(try database.job(kind: "discover", key: "course-1"))
    #expect(requeued.state == .queued)
    #expect(requeued.attempts == 0)
    #expect(requeued.lastError == nil)
}

@Test func finishingAJobThatIsNotRunningThrows() throws {
    let database = try LocalDatabase.inMemory()
    let runAt = try detroit(2030, 9, 15, hour: 9)
    _ = try database.enqueueJob(kind: "discover", key: "course-1", runAt: runAt)
    let job = try #require(try database.job(kind: "discover", key: "course-1"))

    #expect(throws: LocalDatabaseError.jobNotRunning(id: job.id)) {
        try database.finishJob(id: job.id)
    }
}
