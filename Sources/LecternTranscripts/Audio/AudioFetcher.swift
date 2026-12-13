import Foundation

/// Makes a small speech-quality audio file from a lecture recording, using ffmpeg.
public struct AudioFetcher: Sendable {
    private let runner: ProcessRunning
    private let tools: ToolLocator
    private let downloadTimeout: TimeInterval
    private let compressTimeout: TimeInterval
    /// Fetches only the audio of a network source before ffmpeg runs, or nil to let ffmpeg read the whole file.
    private let trackDownload: (any AudioTrackDownloading)?

    /// Creates a fetcher. Time limits are in seconds: 30 minutes to copy the audio, 10 minutes to compress it.
    public init(
        runner: ProcessRunning = SubprocessRunner(),
        tools: ToolLocator = .standard,
        downloadTimeout: TimeInterval = 1800,
        compressTimeout: TimeInterval = 600,
        trackDownload: (any AudioTrackDownloading)? = AudioTrackDownload()
    ) {
        self.runner = runner
        self.tools = tools
        self.downloadTimeout = downloadTimeout
        self.compressTimeout = compressTimeout
        self.trackDownload = trackDownload
    }

    /// Copies the audio track of `source` (an https URL or a local file) and compresses it to mono AAC at 32 kbps in `directory`. Returns the compressed file. The caller owns `directory`.
    public func fetchSpeechAudio(from source: URL, into directory: URL) async throws -> URL {
        guard let ffmpeg = tools.locate("ffmpeg") else {
            throw AudioError.toolMissing("ffmpeg")
        }
        let track = directory.appending(path: "audio-track.m4a")
        let speech = directory.appending(path: "speech.m4a")
        let quiet = ["-nostdin", "-hide_banner", "-loglevel", "error", "-y"]

        let local = try await localCopy(of: source, in: directory)
        defer { if local != source { try? FileManager.default.removeItem(at: local) } }
        // Reconnect flags only apply to network inputs; ffmpeg rejects them for local files.
        var reconnect: [String] = []
        if !local.isFileURL {
            reconnect = ["-reconnect", "1", "-reconnect_streamed", "1", "-reconnect_delay_max", "5"]
        }
        let input = local.isFileURL ? local.path : local.absoluteString
        let copy = quiet + reconnect + ["-i", input, "-vn", "-c:a", "copy", track.path]
        let download = try await runner.run(ffmpeg, arguments: copy, timeout: downloadTimeout)
        try download.requireSuccess(stage: "download")
        defer { try? FileManager.default.removeItem(at: track) }

        let compress = quiet + ["-i", track.path, "-vn", "-ac", "1", "-c:a", "aac", "-b:a", "32k", speech.path]
        let squeeze = try await runner.run(ffmpeg, arguments: compress, timeout: compressTimeout)
        try squeeze.requireSuccess(stage: "compress")
        return speech
    }

    /// A local file holding `source`'s audio, fetched by `trackDownload`, or `source` itself when it's already local, there's no downloader, or the file's layout isn't one the downloader reads.
    private func localCopy(of source: URL, in directory: URL) async throws -> URL {
        guard !source.isFileURL, let trackDownload else { return source }
        let file = directory.appending(path: "source.mp4")
        do {
            try await trackDownload.download(source, to: file)
            return file
        } catch is MP4IndexError {
            try? FileManager.default.removeItem(at: file)
            return source
        } catch let error as CancellationError {
            try? FileManager.default.removeItem(at: file)
            throw error
        } catch {
            try? FileManager.default.removeItem(at: file)
            throw AudioError.failed(stage: "download", status: -1, detail: (error as? URLError).map { "URL error \($0.code.rawValue)" } ?? "Couldn't save the recording's audio")
        }
    }
}
