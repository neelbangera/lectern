/// Why fetching, compressing, or transcribing a lecture's audio failed. Messages never include the recording URL.
public enum AudioError: Error, Sendable, Equatable {
    /// A required tool (`ffmpeg` or `uv`) isn't installed where Lectern looks.
    case toolMissing(String)
    /// A step ran past its time limit and was stopped. `stage` names the step.
    case timedOut(stage: String)
    /// A step exited with a failure status. `detail` is the last line of its stderr, with URLs removed.
    case failed(stage: String, status: Int32, detail: String)
    /// The Parakeet helper's output isn't the expected JSON.
    case badTranscript
}

extension ProcessEnd {
    /// Throws the matching `AudioError` unless the process exited with status 0.
    func requireSuccess(stage: String) throws {
        switch self {
        case .exited(status: 0, _):
            return
        case .exited(let status, let stderr):
            throw AudioError.failed(stage: stage, status: status, detail: Self.detail(stderr))
        case .timedOut:
            throw AudioError.timedOut(stage: stage)
        }
    }

    /// The last line of `stderr` without any token that contains "://". Signed recording URLs never reach an error.
    private static func detail(_ stderr: String) -> String {
        let last = stderr.split(whereSeparator: \.isNewline).last ?? ""
        return last.split(separator: " ").filter { !$0.contains("://") }.joined(separator: " ")
    }
}
