import Foundation

/// Runs `/usr/bin/git` with an argument array, never through a shell.
enum GitProcess {
    /// Exit status and output of one git run.
    struct Output: Sendable {
        var status: Int32
        var output: String
        var error: String
    }

    /// Runs git with `arguments` in `directory` and waits for it to finish. Credential prompts are off, so a missing login fails instead of hanging.
    static func run(_ arguments: [String], in directory: URL) async throws -> Output {
        try await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            process.arguments = arguments
            process.currentDirectoryURL = directory
            process.environment = ProcessInfo.processInfo.environment.merging(["GIT_TERMINAL_PROMPT": "0"]) { _, prompt in prompt }
            let stdout = Pipe()
            let stderr = Pipe()
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = stdout
            process.standardError = stderr
            try process.run()
            let output = stdout.fileHandleForReading.readDataToEndOfFile()
            let error = stderr.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return Output(
                status: process.terminationStatus,
                output: String(decoding: output, as: UTF8.self),
                error: String(decoding: error, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }.value
    }
}
