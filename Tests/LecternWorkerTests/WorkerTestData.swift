import Foundation
import LecternLibrary
import Synchronization
import Testing
@testable import LecternWorker

// Helpers for the worker tests. Every value here is made up, and no test waits in real time.

/// A clock that moves only when a test moves it.
final class FakeClock: Sendable {
    private let time: Mutex<Date>

    init(start: Date) {
        time = Mutex(start)
    }

    /// The current fake time.
    var now: Date {
        time.withLock { $0 }
    }

    /// Moves the clock forward by `seconds`.
    func advance(by seconds: TimeInterval) {
        time.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}

/// Stands in for job bodies: records each run, tracks overlapping runs per kind, and throws when told to.
final class FakeExecutor: Sendable {
    private struct State {
        var runs: [String] = []
        var active: [String: Int] = [:]
        var peak: [String: Int] = [:]
        var error: (any Error)?
    }

    private let state = Mutex(State())

    /// Keys of every run, in the order they started.
    var runKeys: [String] {
        state.withLock { $0.runs }
    }

    /// The most runs of one kind that overlapped.
    func peakConcurrency(kind: String) -> Int {
        state.withLock { $0.peak[kind] ?? 0 }
    }

    /// Makes every later run throw `error`, or succeed when nil.
    func fail(with error: (any Error)?) {
        state.withLock { $0.error = error }
    }

    /// The executor the runner calls for each job.
    func execute(_ job: JobRecord) async throws {
        state.withLock { s in
            s.runs.append(job.key)
            s.active[job.kind, default: 0] += 1
            s.peak[job.kind] = max(s.peak[job.kind] ?? 0, s.active[job.kind] ?? 0)
        }
        // Yield a few times so a broken runner would have a chance to overlap two jobs of one kind.
        for _ in 0..<5 {
            await Task.yield()
        }
        let error = state.withLock { s -> (any Error)? in
            s.active[job.kind, default: 1] -= 1
            return s.error
        }
        if let error {
            throw error
        }
    }
}

/// The error a fake executor throws.
enum FakeFailure: Error {
    case flaky
}

/// A made-up time on the given day, in America/Detroit.
func detroit(_ year: Int, _ month: Int, _ day: Int, hour: Int, minute: Int = 0) throws -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Detroit"))
    return try #require(calendar.date(
        from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
    ))
}

/// A new empty folder under the temporary directory. The test removes it with `defer`.
func makeTemporaryFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory
        .appending(path: "lectern-worker-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}
