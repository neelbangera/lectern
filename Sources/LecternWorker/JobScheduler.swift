import Foundation
import LecternLibrary

/// A job the scheduler queues again every `every` seconds.
public struct PeriodicJob: Hashable, Sendable {
    /// What the job does, such as `discover`.
    public let kind: String
    /// What the job works on within its kind, such as a course id.
    public let key: String
    /// Seconds between runs.
    public let every: TimeInterval

    /// A periodic job with the given kind, key, and period.
    public init(kind: String, key: String, every: TimeInterval) {
        self.kind = kind
        self.key = key
        self.every = every
    }
}

/// Queues periodic jobs as they come due. Its schedule lives in memory, so the first `tick` after launch queues every job.
public actor JobScheduler {
    private let database: LocalDatabase
    private let periodic: [PeriodicJob]
    private let now: @Sendable () -> Date
    private var nextDue: [PeriodicJob: Date] = [:]

    /// A scheduler for the given periodic jobs. `now` is the clock, which tests replace with a fake.
    public init(
        database: LocalDatabase,
        periodic: [PeriodicJob],
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.database = database
        self.periodic = periodic
        self.now = now
    }

    /// Queues each periodic job that is due. A finished job is queued again, and one still queued or running is left alone.
    public func tick() throws {
        let current = now()
        for job in periodic where (nextDue[job] ?? .distantPast) <= current {
            let queued = try database.enqueueJob(kind: job.kind, key: job.key, runAt: current)
            if !queued {
                _ = try database.requeueJob(kind: job.kind, key: job.key, runAt: current)
            }
            nextDue[job] = current.addingTimeInterval(job.every)
        }
    }
}
