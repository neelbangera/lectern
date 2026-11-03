import Foundation
import GRDB

extension LocalDatabase {
    /// Queues a job due at `runAt`. Returns false, and changes nothing, when a job with this kind and key exists in any state.
    public func enqueueJob(kind: String, key: String, runAt: Date) throws -> Bool {
        try queue.write { db in
            try db.execute(sql: """
                INSERT INTO jobs (kind, "key", state, attempts, nextRunAt)
                VALUES (?, ?, ?, 0, ?)
                ON CONFLICT(kind, "key") DO NOTHING
                """, arguments: [kind, key, JobState.queued.rawValue, runAt])
            return db.changesCount == 1
        }
    }

    /// Queues a succeeded or failed job again, due at `runAt`, with its attempts reset. Returns false when the job is missing or still queued or running.
    public func requeueJob(kind: String, key: String, runAt: Date) throws -> Bool {
        try queue.write { db in
            try db.execute(sql: """
                UPDATE jobs SET state = ?, attempts = 0, nextRunAt = ?, lastError = NULL
                WHERE kind = ? AND "key" = ? AND state IN (?, ?)
                """, arguments: [
                    JobState.queued.rawValue, runAt, kind, key,
                    JobState.succeeded.rawValue, JobState.failed.rawValue,
                ])
            return db.changesCount == 1
        }
    }

    /// Marks the earliest due queued job of `kind` as running and returns it. Returns nil while another job of that kind is running.
    public func claimJob(kind: String, now: Date) throws -> JobRecord? {
        try queue.write { db in
            let runningCount = try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM jobs WHERE kind = ? AND state = ?",
                arguments: [kind, JobState.running.rawValue]
            ) ?? 0
            guard runningCount == 0 else { return nil }
            guard let row = try Row.fetchOne(db, sql: """
                SELECT * FROM jobs WHERE kind = ? AND state = ? AND nextRunAt <= ?
                ORDER BY nextRunAt, id LIMIT 1
                """, arguments: [kind, JobState.queued.rawValue, now]) else {
                return nil
            }
            var job = try Self.jobRecord(from: row)
            try db.execute(
                sql: "UPDATE jobs SET state = ? WHERE id = ?",
                arguments: [JobState.running.rawValue, job.id]
            )
            job.state = .running
            return job
        }
    }

    /// Marks a running job as succeeded.
    public func finishJob(id: Int) throws {
        try queue.write { db in
            try db.execute(
                sql: "UPDATE jobs SET state = ?, lastError = NULL WHERE id = ? AND state = ?",
                arguments: [JobState.succeeded.rawValue, id, JobState.running.rawValue]
            )
            guard db.changesCount == 1 else { throw LocalDatabaseError.jobNotRunning(id: id) }
        }
    }

    /// Records a failed run of a running job. With `retryAt` the job is queued for that time; without it the job is failed for good.
    public func failJob(id: Int, message: String, retryAt: Date?) throws {
        let state = retryAt == nil ? JobState.failed : JobState.queued
        try queue.write { db in
            try db.execute(sql: """
                UPDATE jobs SET state = ?, attempts = attempts + 1, nextRunAt = COALESCE(?, nextRunAt), lastError = ?
                WHERE id = ? AND state = ?
                """, arguments: [state.rawValue, retryAt, message, id, JobState.running.rawValue])
            guard db.changesCount == 1 else { throw LocalDatabaseError.jobNotRunning(id: id) }
        }
    }

    /// Puts a running job back in the queue as it was, without counting an attempt, for a job that couldn't start yet.
    public func releaseJob(id: Int) throws {
        try queue.write { db in
            try db.execute(
                sql: "UPDATE jobs SET state = ? WHERE id = ? AND state = ?",
                arguments: [JobState.queued.rawValue, id, JobState.running.rawValue]
            )
            guard db.changesCount == 1 else { throw LocalDatabaseError.jobNotRunning(id: id) }
        }
    }

    /// Queues every running job again, due at `now`, because the app stopped while they ran. Counts each as an attempt. Returns how many.
    public func recoverRunningJobs(now: Date) throws -> Int {
        try queue.write { db in
            try db.execute(sql: """
                UPDATE jobs SET state = ?, attempts = attempts + 1, nextRunAt = ?, lastError = ?
                WHERE state = ?
                """, arguments: [
                    JobState.queued.rawValue, now, "Interrupted before it finished", JobState.running.rawValue,
                ])
            return db.changesCount
        }
    }

    /// Kinds that have a queued job due at `now`, sorted by name.
    public func dueJobKinds(now: Date) throws -> [String] {
        try queue.read { db in
            try String.fetchAll(db, sql: """
                SELECT DISTINCT kind FROM jobs WHERE state = ? AND nextRunAt <= ? ORDER BY kind
                """, arguments: [JobState.queued.rawValue, now])
        }
    }

    /// The job with this kind and key, or nil when none exists.
    public func job(kind: String, key: String) throws -> JobRecord? {
        try queue.read { db in
            try Row.fetchOne(
                db,
                sql: "SELECT * FROM jobs WHERE kind = ? AND \"key\" = ?",
                arguments: [kind, key]
            ).map(Self.jobRecord(from:))
        }
    }

    /// Reads a job from a row of `jobs`.
    static func jobRecord(from row: Row) throws -> JobRecord {
        let stateName: String = row["state"]
        guard let state = JobState(rawValue: stateName) else {
            throw LocalDatabaseError.invalidValue(column: "state")
        }
        return JobRecord(
            id: row["id"],
            kind: row["kind"],
            key: row["key"],
            state: state,
            attempts: row["attempts"],
            nextRunAt: row["nextRunAt"],
            lastError: row["lastError"]
        )
    }
}
