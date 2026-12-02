import Foundation
import LecternCore
@testable import LecternQuiz

/// A runner that records each call and replies with canned JSON.
final class FakeRunner: ClaudeRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [ClaudeCall] = []
    private let reply: Data

    init(reply: String) {
        self.reply = Data(reply.utf8)
    }

    var calls: [ClaudeCall] { lock.withLock { recorded } }

    func run(_ call: ClaudeCall) async throws -> Data {
        lock.withLock { recorded.append(call) }
        return reply
    }
}

/// A new empty folder under the temporary directory.
func makeTemporaryFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "LecternQuizTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

/// Writes an executable shell script named `claude` into `folder`.
func writeFakeClaude(_ body: String, in folder: URL) throws -> URL {
    let script = folder.appending(path: "claude")
    try ("#!/bin/sh\n" + body + "\n").write(to: script, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
    return script
}

/// A ten-minute made-up transcript: one segment every 10 s, each ending 8 s after it starts.
func tenMinuteTranscript() -> [TranscriptSegment] {
    (0..<60).map { index in
        TranscriptSegment(
            start: Double(index * 10),
            end: Double(index * 10 + 8),
            text: "Made-up line \(index).",
            source: .leccap
        )
    }
}

/// A draft with two key points.
func draft(_ time: Double, _ question: String = "Explain the idea.") -> CheckpointDraft {
    CheckpointDraft(time: time, question: question, keyPoints: ["first point", "second point"], modelAnswer: "An answer.")
}

/// A call with short made-up text.
func sampleCall(timeout: TimeInterval = 30) -> ClaudeCall {
    ClaudeCall(
        prompt: "Made-up prompt.",
        systemPrompt: "Made-up rules.",
        schema: #"{"type":"object"}"#,
        model: .haiku,
        effort: .low,
        timeout: timeout
    )
}

/// Whether a process with this id still exists.
func processExists(_ pid: Int32) -> Bool {
    kill(pid, 0) == 0 || errno != ESRCH
}
