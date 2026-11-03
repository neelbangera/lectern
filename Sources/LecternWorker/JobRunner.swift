import Foundation
import LecternLibrary

/// Thrown by a job body that can't run yet, such as one whose sign-in expired. The job goes back to the queue as it was, without using an attempt.
public struct JobPaused: Error, Sendable {
    /// Creates the error.
    public init() {}
}

/// Runs due jobs from the local database. Jobs of one kind run one at a time, and failures retry under a `RetryPolicy`.
public struct JobRunner: Sendable {
    private let database: LocalDatabase
    private let policy: RetryPolicy
    private let now: @Sendable () -> Date
    private let execute: @Sendable (JobRecord) async throws -> Void

    /// A runner that hands each due job to `execute`. `now` is the clock, which tests replace with a fake.
    public init(
        database: LocalDatabase,
        policy: RetryPolicy = .standard,
        now: @escaping @Sendable () -> Date = { Date() },
        execute: @escaping @Sendable (JobRecord) async throws -> Void
    ) {
        self.database = database
        self.policy = policy
        self.now = now
        self.execute = execute
    }

    /// Queues the jobs left running when the app last stopped. Call once at launch, before `runDue`. Returns how many.
    public func recoverInterrupted() throws -> Int {
        try database.recoverRunningJobs(now: now())
    }

    /// Runs every job due now. Kinds run side by side, and each kind runs its jobs in turn. A kind that `isPaused` reports waits without using attempts, such as while a sign-in has expired; it is asked before each job.
    public func runDue(isPaused: @escaping @Sendable (String) async -> Bool = { _ in false }) async throws {
        let kinds = try database.dueJobKinds(now: now())
        try await withThrowingTaskGroup(of: Void.self) { group in
            for kind in kinds {
                group.addTask { try await self.drain(kind: kind, isPaused: isPaused) }
            }
            try await group.waitForAll()
        }
    }

    /// Runs jobs of one kind until none is due, the kind is paused, or a job reports `JobPaused`.
    private func drain(kind: String, isPaused: @Sendable (String) async -> Bool) async throws {
        while await !isPaused(kind), let job = try database.claimJob(kind: kind, now: now()) {
            guard try await run(job) else { return }
        }
    }

    /// Runs one claimed job and records how it went. Returns false when the job was paused and put back.
    private func run(_ job: JobRecord) async throws -> Bool {
        // Interrupted runs count as attempts, so a job that keeps crashing the app stops here.
        guard job.attempts < policy.maxAttempts else {
            try database.failJob(id: job.id, message: "Gave up after \(job.attempts) attempts", retryAt: nil)
            return true
        }
        do {
            try await execute(job)
        } catch is JobPaused {
            try database.releaseJob(id: job.id)
            return false
        } catch {
            let failures = job.attempts + 1
            let retryAt = failures < policy.maxAttempts
                ? now().addingTimeInterval(policy.delay(afterAttempts: failures))
                : nil
            try database.failJob(id: job.id, message: String(describing: error), retryAt: retryAt)
            return true
        }
        try database.finishJob(id: job.id)
        return true
    }
}
