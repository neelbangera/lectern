import Foundation
import LecternLibrary
import Testing
@testable import LecternWorker

@Test func runnerRunsDueJobAndMarksItSucceeded() async throws {
    let clock = FakeClock(start: try detroit(2030, 9, 15, hour: 9))
    let database = try LocalDatabase.inMemory()
    let executor = FakeExecutor()
    let runner = JobRunner(database: database, now: { clock.now }, execute: executor.execute)
    _ = try database.enqueueJob(kind: "discover", key: "course-1", runAt: clock.now)

    try await runner.runDue()

    #expect(executor.runKeys == ["course-1"])
    let job = try #require(try database.job(kind: "discover", key: "course-1"))
    #expect(job.state == .succeeded)
    #expect(job.attempts == 0)
}

@Test func runnerWaitsUntilAJobIsDue() async throws {
    let clock = FakeClock(start: try detroit(2030, 9, 15, hour: 9))
    let database = try LocalDatabase.inMemory()
    let executor = FakeExecutor()
    let runner = JobRunner(database: database, now: { clock.now }, execute: executor.execute)
    _ = try database.enqueueJob(kind: "discover", key: "course-1", runAt: clock.now.addingTimeInterval(60))

    try await runner.runDue()
    #expect(executor.runKeys.isEmpty)

    clock.advance(by: 60)
    try await runner.runDue()
    #expect(executor.runKeys == ["course-1"])
}

@Test func failedRunsBackOffExponentiallyThenGiveUp() async throws {
    let clock = FakeClock(start: try detroit(2030, 9, 15, hour: 9))
    let database = try LocalDatabase.inMemory()
    let executor = FakeExecutor()
    executor.fail(with: FakeFailure.flaky)
    let runner = JobRunner(database: database, now: { clock.now }, execute: executor.execute)
    _ = try database.enqueueJob(kind: "resolve", key: "recording-1", runAt: clock.now)

    // Each failed run waits twice as long as the one before, and the job is not run early.
    for (index, wait) in [5.0, 10, 20, 40].enumerated() {
        try await runner.runDue()
        let job = try #require(try database.job(kind: "resolve", key: "recording-1"))
        #expect(job.state == .queued)
        #expect(job.attempts == index + 1)
        #expect(job.nextRunAt == clock.now.addingTimeInterval(wait))
        #expect(job.lastError == String(describing: FakeFailure.flaky))

        clock.advance(by: wait - 1)
        try await runner.runDue()
        #expect(executor.runKeys.count == index + 1)
        clock.advance(by: 1)
    }

    // The fifth failed run uses up the policy's attempts, so the job is failed for good.
    try await runner.runDue()
    let failed = try #require(try database.job(kind: "resolve", key: "recording-1"))
    #expect(failed.state == .failed)
    #expect(failed.attempts == 5)

    clock.advance(by: 86_400)
    try await runner.runDue()
    #expect(executor.runKeys.count == 5)
}

@Test func runnerRunsJobsOfOneKindOneAtATime() async throws {
    let clock = FakeClock(start: try detroit(2030, 9, 15, hour: 9))
    let database = try LocalDatabase.inMemory()
    let executor = FakeExecutor()
    let runner = JobRunner(database: database, now: { clock.now }, execute: executor.execute)
    for course in ["course-1", "course-2", "course-3"] {
        _ = try database.enqueueJob(kind: "discover", key: course, runAt: clock.now)
    }
    _ = try database.enqueueJob(kind: "resolve", key: "recording-1", runAt: clock.now)

    try await runner.runDue()

    #expect(executor.runKeys.count == 4)
    #expect(executor.peakConcurrency(kind: "discover") == 1)
    #expect(executor.peakConcurrency(kind: "resolve") == 1)
}

@Test func jobLeftRunningByAStoppedAppRunsAfterRestart() async throws {
    let folder = try makeTemporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let path = folder.appending(path: "lectern.sqlite").path()
    let clock = FakeClock(start: try detroit(2030, 9, 15, hour: 9))

    // The first launch claims a job and stops before finishing it.
    do {
        let database = try LocalDatabase(path: path)
        _ = try database.enqueueJob(kind: "discover", key: "course-1", runAt: clock.now)
        _ = try database.claimJob(kind: "discover", now: clock.now)
    }

    let database = try LocalDatabase(path: path)
    let executor = FakeExecutor()
    let runner = JobRunner(database: database, now: { clock.now }, execute: executor.execute)
    #expect(try runner.recoverInterrupted() == 1)

    let recovered = try #require(try database.job(kind: "discover", key: "course-1"))
    #expect(recovered.state == .queued)
    #expect(recovered.attempts == 1)
    #expect(recovered.lastError == "Interrupted before it finished")

    try await runner.runDue()
    #expect(executor.runKeys == ["course-1"])
    #expect(try database.job(kind: "discover", key: "course-1")?.state == .succeeded)
}

@Test func jobInterruptedTooManyTimesIsFailedInsteadOfRerun() async throws {
    let clock = FakeClock(start: try detroit(2030, 9, 15, hour: 9))
    let database = try LocalDatabase.inMemory()
    let executor = FakeExecutor()
    let runner = JobRunner(database: database, now: { clock.now }, execute: executor.execute)
    _ = try database.enqueueJob(kind: "discover", key: "course-1", runAt: clock.now)

    // Each launch claims the job and then dies while it runs.
    for _ in 0..<RetryPolicy.standard.maxAttempts {
        _ = try database.claimJob(kind: "discover", now: clock.now)
        _ = try runner.recoverInterrupted()
    }

    try await runner.runDue()
    #expect(executor.runKeys.isEmpty)
    #expect(try database.job(kind: "discover", key: "course-1")?.state == .failed)
}

@Test func runnerLeavesPausedKindsQueuedWithoutUsingAttempts() async throws {
    let clock = FakeClock(start: try detroit(2030, 9, 15, hour: 9))
    let database = try LocalDatabase.inMemory()
    let executor = FakeExecutor()
    let runner = JobRunner(database: database, now: { clock.now }, execute: executor.execute)
    _ = try database.enqueueJob(kind: "discover", key: "course-1", runAt: clock.now)
    _ = try database.enqueueJob(kind: "publish", key: "all", runAt: clock.now)

    try await runner.runDue { $0 == "discover" }

    #expect(executor.runKeys == ["all"])
    let waiting = try #require(try database.job(kind: "discover", key: "course-1"))
    #expect(waiting.state == .queued)
    #expect(waiting.attempts == 0)
}

@Test func runnerPutsAPausedJobBackWithoutUsingAnAttempt() async throws {
    let clock = FakeClock(start: try detroit(2030, 9, 15, hour: 9))
    let database = try LocalDatabase.inMemory()
    let runner = JobRunner(database: database, now: { clock.now }) { _ in throw JobPaused() }
    _ = try database.enqueueJob(kind: "discover", key: "course-1", runAt: clock.now)

    try await runner.runDue { _ in false }

    let job = try #require(try database.job(kind: "discover", key: "course-1"))
    #expect(job.state == .queued)
    #expect(job.attempts == 0)
}
