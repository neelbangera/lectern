import Foundation

/// How a subprocess ended.
public enum ProcessEnd: Sendable, Equatable {
    /// The process exited on its own with `status`, and `stderr` is its error output.
    case exited(status: Int32, stderr: String)
    /// The process ran past its time limit and was stopped.
    case timedOut
}

/// Runs an executable with an argument array and a time limit. Injected so tests need no ffmpeg or Parakeet.
public protocol ProcessRunning: Sendable {
    /// Runs `executable` with `arguments` and waits for it to end, or for `timeout` seconds to pass.
    func run(_ executable: URL, arguments: [String], timeout: TimeInterval) async throws -> ProcessEnd
}

/// Runs real processes with `Process`. Arguments go in an array, never through a shell.
public struct SubprocessRunner: ProcessRunning {
    /// Creates a runner.
    public init() {}

    /// Starts the process and stops it with SIGTERM, then SIGKILL after 5 s, if it runs past `timeout`.
    /// Runs on a GCD background queue rather than a Swift cooperative thread so `DispatchSemaphore.wait` never starves the cooperative pool.
    public func run(_ executable: URL, arguments: [String], timeout: TimeInterval) async throws -> ProcessEnd {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    continuation.resume(returning: try Self.runAndWait(executable, arguments: arguments, timeout: timeout))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Blocks the calling thread until the process ends or times out. Only call it from a background task.
    private static func runAndWait(_ executable: URL, arguments: [String], timeout: TimeInterval) throws -> ProcessEnd {
        // Stderr goes to a temporary file rather than a pipe, so a chatty child can't block while we wait.
        let errorFile = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        FileManager.default.createFile(atPath: errorFile.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: errorFile) }
        let errorLog = try FileHandle(forWritingTo: errorFile)
        defer { try? errorLog.close() }

        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errorLog
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        try process.run()

        if exited.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            if exited.wait(timeout: .now() + 5) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                exited.wait()
            }
            return .timedOut
        }
        let stderr = (try? String(contentsOf: errorFile, encoding: .utf8)) ?? ""
        return .exited(status: process.terminationStatus, stderr: stderr)
    }
}
