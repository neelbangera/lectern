import Foundation
import LecternCore

/// Runs the Parakeet helper (`tools/parakeet/transcribe.py`) with `uv` (auto-installing a verified standalone `uv` on first use when needed) and reads the segments it writes.
public struct ParakeetTranscriber: Sendable {
    private let script: URL
    private let runner: ProcessRunning
    private let tools: ToolLocator
    private let installer: (any UvInstalling)?
    private let timeout: TimeInterval

    /// Creates a transcriber for the helper at `script`. The time limit is in seconds and defaults to 30 minutes.
    public init(
        script: URL,
        runner: ProcessRunning = SubprocessRunner(),
        tools: ToolLocator = .standard,
        installer: (any UvInstalling)? = UvInstaller.shared,
        timeout: TimeInterval = 1800
    ) {
        self.script = script
        self.runner = runner
        self.tools = tools
        self.installer = installer
        self.timeout = timeout
    }

    /// Transcribes `audio` and returns its segments, tagged with source `.parakeet`. The helper's JSON stays in `directory`, which the caller owns.
    public func transcribe(_ audio: URL, into directory: URL) async throws -> [TranscriptSegment] {
        let uv: URL
        if let existing = tools.locate("uv") {
            uv = existing
        } else if let installer {
            uv = try await installer.ensureInstalled()
        } else {
            throw AudioError.toolMissing("uv")
        }
        let output = directory.appending(path: "parakeet.json")
        let arguments = ["run", "--managed-python", script.path, audio.path, output.path]
        let end = try await runner.run(uv, arguments: arguments, timeout: timeout)
        try end.requireSuccess(stage: "transcribe")
        guard let data = try? Data(contentsOf: output) else {
            throw AudioError.badTranscript
        }
        return try Self.segments(from: data)
    }

    /// Reads the helper's `{"segments": [...]}` JSON. Word timings are dropped, since `TranscriptSegment` has no place for them.
    static func segments(from data: Data) throws -> [TranscriptSegment] {
        guard let output = try? JSONDecoder().decode(Output.self, from: data) else {
            throw AudioError.badTranscript
        }
        return output.segments.map {
            TranscriptSegment(start: $0.start, end: $0.end, text: $0.text, source: .parakeet)
        }
    }

    /// The part of the helper's JSON that Lectern reads.
    private struct Output: Decodable {
        struct Segment: Decodable {
            let start: Double
            let end: Double
            let text: String
        }
        let segments: [Segment]
    }
}
