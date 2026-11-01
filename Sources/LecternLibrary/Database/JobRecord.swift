import Foundation

/// One row of the `jobs` table: a unit of background work, identified by its kind and key.
public struct JobRecord: Equatable, Sendable {
    /// Row id.
    public var id: Int
    /// What the job does, such as `discover`.
    public var kind: String
    /// What the job works on within its kind, such as a course id.
    public var key: String
    /// Where the job is in its life.
    public var state: JobState
    /// Failed or interrupted runs so far.
    public var attempts: Int
    /// Earliest time the job may run.
    public var nextRunAt: Date
    /// Message from the last failed or interrupted run, if any.
    public var lastError: String?

    /// A job record with every field given.
    public init(
        id: Int,
        kind: String,
        key: String,
        state: JobState,
        attempts: Int,
        nextRunAt: Date,
        lastError: String?
    ) {
        self.id = id
        self.kind = kind
        self.key = key
        self.state = state
        self.attempts = attempts
        self.nextRunAt = nextRunAt
        self.lastError = lastError
    }
}

/// Where a job is in its life. Succeeded and failed jobs keep their row until they are requeued.
public enum JobState: String, Equatable, Sendable {
    /// Waiting to run at or after `nextRunAt`.
    case queued
    /// Claimed by a runner and not yet finished.
    case running
    /// Finished without error.
    case succeeded
    /// Used up its attempts. Only `requeueJob` makes it run again.
    case failed
}
