import Foundation
import LecternLibrary
import Testing
@testable import LecternWorker

@Test func periodicJobRunsWhenDueAndNotBeforeItsPeriod() async throws {
    let clock = FakeClock(start: try detroit(2030, 9, 15, hour: 9))
    let database = try LocalDatabase.inMemory()
    let executor = FakeExecutor()
    let runner = JobRunner(database: database, now: { clock.now }, execute: executor.execute)
    let scheduler = JobScheduler(
        database: database,
        periodic: [PeriodicJob(kind: "discover", key: "course-1", every: 3 * 3600)],
        now: { clock.now }
    )

    try await scheduler.tick()
    try await runner.runDue()
    #expect(executor.runKeys == ["course-1"])

    clock.advance(by: 3600)
    try await scheduler.tick()
    try await runner.runDue()
    #expect(executor.runKeys.count == 1)

    clock.advance(by: 2 * 3600)
    try await scheduler.tick()
    try await runner.runDue()
    #expect(executor.runKeys.count == 2)
}

@Test func schedulerLeavesAQueuedJobAlone() async throws {
    let start = try detroit(2030, 9, 15, hour: 9)
    let clock = FakeClock(start: start)
    let database = try LocalDatabase.inMemory()
    let scheduler = JobScheduler(
        database: database,
        periodic: [PeriodicJob(kind: "discover", key: "course-1", every: 3600)],
        now: { clock.now }
    )

    try await scheduler.tick()
    clock.advance(by: 3600)
    try await scheduler.tick()

    // The second tick found the job still queued, so it kept its original run time.
    let job = try #require(try database.job(kind: "discover", key: "course-1"))
    #expect(job.state == .queued)
    #expect(job.nextRunAt == start)
}

@Test func schedulerQueuesAFailedPeriodicJobAgain() async throws {
    let clock = FakeClock(start: try detroit(2030, 9, 15, hour: 9))
    let database = try LocalDatabase.inMemory()
    let executor = FakeExecutor()
    executor.fail(with: FakeFailure.flaky)
    let runner = JobRunner(
        database: database,
        policy: RetryPolicy(maxAttempts: 1, initialDelay: 5, maxDelay: 5),
        now: { clock.now },
        execute: executor.execute
    )
    let scheduler = JobScheduler(
        database: database,
        periodic: [PeriodicJob(kind: "syncSlides", key: "course-1", every: 3600)],
        now: { clock.now }
    )

    try await scheduler.tick()
    try await runner.runDue()
    #expect(try database.job(kind: "syncSlides", key: "course-1")?.state == .failed)

    executor.fail(with: nil)
    clock.advance(by: 3600)
    try await scheduler.tick()
    try await runner.runDue()
    #expect(executor.runKeys.count == 2)
    #expect(try database.job(kind: "syncSlides", key: "course-1")?.state == .succeeded)
}
