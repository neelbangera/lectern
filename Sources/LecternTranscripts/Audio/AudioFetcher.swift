import Foundation

/// Makes a small speech-quality audio file from a lecture recording using native macOS AVFoundation (no `ffmpeg` required).
public struct AudioFetcher: Sendable {
    private let converter: any AudioConverting
    /// Fetches only the audio of a network source before converting, or nil to let AVFoundation read the URL directly.
    private let trackDownload: (any AudioTrackDownloading)?

    /// Creates a fetcher using `converter` (native AVFoundation by default) and `trackDownload` (parallel MP4 audio range fetcher by default).
    public init(
        converter: any AudioConverting = AVFoundationAudioConverter(),
        trackDownload: (any AudioTrackDownloading)? = AudioTrackDownload()
    ) {
        self.converter = converter
        self.trackDownload = trackDownload
    }

    /// Extracts the audio track of `source` (an https URL or a local file) and compresses it to mono AAC at 32 kbps in `directory`.
    /// Returns the compressed `.m4a` file. The caller owns `directory`.
    public func fetchSpeechAudio(from source: URL, into directory: URL) async throws -> URL {
        let speech = directory.appending(path: "speech.m4a")
        let local = try await localCopy(of: source, in: directory)
        defer { if local != source { try? FileManager.default.removeItem(at: local) } }

        try await converter.convertToSpeechM4A(from: local, to: speech)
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
