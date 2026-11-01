import Foundation

/// Makes a small speech-quality audio file from a lecture recording, using ffmpeg.
public struct AudioFetcher: Sendable {
    private let runner: ProcessRunning
    private let tools: ToolLocator
    private let downloadTimeout: TimeInterval
    private let compressTimeout: TimeInterval

    /// Creates a fetcher. Time limits are in seconds: 30 minutes to copy the audio, 10 minutes to compress it.
    public init(
        runner: ProcessRunning = SubprocessRunner(),
        tools: ToolLocator = .standard,
        downloadTimeout: TimeInterval = 1800,
        compressTimeout: TimeInterval = 600
    ) {
        self.runner = runner
        self.tools = tools
        self.downloadTimeout = downloadTimeout
        self.compressTimeout = compressTimeout
    }

    /// Copies the audio track of `source` (an https URL or a local file) and compresses it to mono AAC at 32 kbps in `directory`. Returns the compressed file. The caller owns `directory`.
    public func fetchSpeechAudio(from source: URL, into directory: URL) async throws -> URL {
        guard let ffmpeg = tools.locate("ffmpeg") else {
            throw AudioError.toolMissing("ffmpeg")
        }
        let track = directory.appending(path: "audio-track.m4a")
        let speech = directory.appending(path: "speech.m4a")
        let quiet = ["-nostdin", "-hide_banner", "-loglevel", "error", "-y"]

        // Reconnect flags only apply to network inputs; ffmpeg rejects them for local files.
        var reconnect: [String] = []
        if !source.isFileURL {
            reconnect = ["-reconnect", "1", "-reconnect_streamed", "1", "-reconnect_delay_max", "5"]
        }
        let input = source.isFileURL ? source.path : source.absoluteString
        let copy = quiet + reconnect + ["-i", input, "-vn", "-c:a", "copy", track.path]
        let download = try await runner.run(ffmpeg, arguments: copy, timeout: downloadTimeout)
        try download.requireSuccess(stage: "download")
        defer { try? FileManager.default.removeItem(at: track) }

        let compress = quiet + ["-i", track.path, "-vn", "-ac", "1", "-c:a", "aac", "-b:a", "32k", speech.path]
        let squeeze = try await runner.run(ffmpeg, arguments: compress, timeout: compressTimeout)
        try squeeze.requireSuccess(stage: "compress")
        return speech
    }
}
