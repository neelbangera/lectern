import Foundation

/// How failed jobs are retried: the wait doubles after each failed run, up to a cap, and a job gives up after `maxAttempts` failed runs.
public struct RetryPolicy: Equatable, Sendable {
    /// Failed runs allowed before a job is marked failed for good.
    public let maxAttempts: Int
    /// Wait after the first failed run, in seconds.
    public let initialDelay: TimeInterval
    /// Longest wait between runs, in seconds.
    public let maxDelay: TimeInterval

    /// Five failed runs, waiting 5 seconds after the first and at most an hour between runs.
    public static let standard = RetryPolicy(maxAttempts: 5, initialDelay: 5, maxDelay: 3600)

    /// A policy with the given limits.
    public init(maxAttempts: Int, initialDelay: TimeInterval, maxDelay: TimeInterval) {
        self.maxAttempts = maxAttempts
        self.initialDelay = initialDelay
        self.maxDelay = maxDelay
    }

    /// Seconds to wait after `attempts` failed runs: `initialDelay` doubled once per earlier failure, at most `maxDelay`.
    public func delay(afterAttempts attempts: Int) -> TimeInterval {
        min(initialDelay * pow(2, Double(max(attempts, 1) - 1)), maxDelay)
    }
}
