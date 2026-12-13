@preconcurrency import AVFoundation
import Foundation
import Testing
@testable import LecternTranscripts

// Made-up locations only. Real recording URLs are signed and must never be written here.
private let signedURL = URL(string: "https://media.example.test/lecture.mp4?X-Amz-Signature=made-up")!

private actor FakeAudioConverter: AudioConverting {
    struct Call: Sendable, Equatable {
        let source: URL
        let destination: URL
    }

    private(set) var calls: [Call] = []
    private let error: (any Error)?

    init(error: (any Error)? = nil) {
        self.error = error
    }

    func convertToSpeechM4A(from source: URL, to destination: URL) async throws {
        calls.append(Call(source: source, destination: destination))
        if let error { throw error }
        FileManager.default.createFile(atPath: destination.path, contents: Data("m4a".utf8))
    }
}

@Test func localSourceIsConvertedDirectlyToSpeechM4A() async throws {
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let converter = FakeAudioConverter()
    let source = URL(fileURLWithPath: "/tmp/made-up/lecture.mp4")
    let fetcher = AudioFetcher(converter: converter)

    let speech = try await fetcher.fetchSpeechAudio(from: source, into: folder)

    #expect(speech == folder.appending(path: "speech.m4a"))
    #expect(await converter.calls == [
        FakeAudioConverter.Call(source: source, destination: speech),
    ])
}

@Test func networkSourceWithoutDownloaderIsPassedDirectlyToConverter() async throws {
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let converter = FakeAudioConverter()
    let fetcher = AudioFetcher(converter: converter, trackDownload: nil)

    let speech = try await fetcher.fetchSpeechAudio(from: signedURL, into: folder)

    #expect(await converter.calls == [
        FakeAudioConverter.Call(source: signedURL, destination: speech),
    ])
}

@Test func networkSourceIsDownloadedFirstAndConvertedLocally() async throws {
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let converter = FakeAudioConverter()
    let download = FakeTrackDownload()
    let fetcher = AudioFetcher(converter: converter, trackDownload: download)

    let speech = try await fetcher.fetchSpeechAudio(from: signedURL, into: folder)

    let local = folder.appending(path: "source.mp4")
    #expect(await download.calls == [signedURL])
    #expect(await converter.calls == [
        FakeAudioConverter.Call(source: local, destination: speech),
    ])
    // The local sparse copy is removed once converted.
    #expect(!FileManager.default.fileExists(atPath: local.path))
}

@Test func unreadableLayoutFallsBackToReadingTheURLDirectly() async throws {
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let converter = FakeAudioConverter()
    let fetcher = AudioFetcher(
        converter: converter,
        trackDownload: FakeTrackDownload(error: MP4IndexError.unsupported)
    )

    let speech = try await fetcher.fetchSpeechAudio(from: signedURL, into: folder)

    #expect(await converter.calls == [
        FakeAudioConverter.Call(source: signedURL, destination: speech),
    ])
}

@Test func failedTrackDownloadStopsWithoutConverting() async throws {
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let converter = FakeAudioConverter()
    let fetcher = AudioFetcher(
        converter: converter,
        trackDownload: FakeTrackDownload(error: URLError(.timedOut))
    )

    let error = await #expect(throws: AudioError.self) {
        try await fetcher.fetchSpeechAudio(from: signedURL, into: folder)
    }

    #expect(error == .failed(stage: "download", status: -1, detail: "URL error \(URLError.Code.timedOut.rawValue)"))
    #expect(await converter.calls.isEmpty)
}

@Test func failedConversionPropagatesCompressErrorAndCleansUpTempCopy() async throws {
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let converter = FakeAudioConverter(error: AudioError.failed(stage: "compress", status: -1, detail: "No audio track found"))
    let download = FakeTrackDownload()
    let fetcher = AudioFetcher(converter: converter, trackDownload: download)

    let error = await #expect(throws: AudioError.self) {
        try await fetcher.fetchSpeechAudio(from: signedURL, into: folder)
    }

    #expect(error == .failed(stage: "compress", status: -1, detail: "No audio track found"))
    #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "source.mp4").path))
}

@Test func avFoundationConverterConvertsSyntheticWavToMonoM4A() async throws {
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let wav = folder.appending(path: "tone.wav")
    try writeSyntheticSineWave(to: wav, sampleRate: 44_100, durationSeconds: 0.5)

    let fetcher = AudioFetcher(converter: AVFoundationAudioConverter(), trackDownload: nil)
    let speech = try await fetcher.fetchSpeechAudio(from: wav, into: folder)

    #expect(FileManager.default.fileExists(atPath: speech.path))
    let asset = AVURLAsset(url: speech)
    let tracks = try await asset.loadTracks(withMediaType: .audio)
    #expect(tracks.count == 1)
    let duration = try await asset.load(.duration)
    #expect(duration.seconds > 0.35 && duration.seconds < 0.7)
}

@Test func avFoundationConverterScrubsSignedURLsFromErrorMessages() {
    let raw = "Cannot open \(signedURL.absoluteString) server returned 403"
    #expect(AVFoundationAudioConverter.scrub(raw) == "Cannot open server returned 403")
    #expect(!AVFoundationAudioConverter.scrub(raw).contains("X-Amz-Signature"))
}

@Test func toolLocatorPicksTheFirstFolderWithTheExecutable() throws {
    let empty = try makeScratchFolder()
    let tools = try makeToolFolder(["uv"])
    defer { try? FileManager.default.removeItem(at: empty); try? FileManager.default.removeItem(at: tools) }

    let locator = ToolLocator(directories: [empty.path, tools.path])

    #expect(locator.locate("uv") == tools.appending(path: "uv"))
    #expect(locator.locate("missing-tool") == nil)
    #expect(ToolLocator.standard.directories.contains(ToolLocator.managedBinDirectory.path))
}

/// Writes a valid 16-bit stereo PCM WAV file with a 440 Hz sine wave using pure Swift (no external tools).
private func writeSyntheticSineWave(to url: URL, sampleRate: Int, durationSeconds: Double) throws {
    let channels = 2
    let bitsPerSample = 16
    let frameCount = Int(Double(sampleRate) * durationSeconds)
    let dataSize = frameCount * channels * (bitsPerSample / 8)
    let chunkSize = 36 + dataSize

    var wav = Data(capacity: 44 + dataSize)
    func appendASCII(_ s: String) { wav.append(contentsOf: s.utf8) }
    func appendLE<T: FixedWidthInteger>(_ v: T) {
        var le = v.littleEndian
        withUnsafeBytes(of: &le) { wav.append(contentsOf: $0) }
    }

    appendASCII("RIFF")
    appendLE(UInt32(chunkSize))
    appendASCII("WAVE")
    appendASCII("fmt ")
    appendLE(UInt32(16))
    appendLE(UInt16(1)) // PCM
    appendLE(UInt16(channels))
    appendLE(UInt32(sampleRate))
    appendLE(UInt32(sampleRate * channels * (bitsPerSample / 8)))
    appendLE(UInt16(channels * (bitsPerSample / 8)))
    appendLE(UInt16(bitsPerSample))
    appendASCII("data")
    appendLE(UInt32(dataSize))

    for frame in 0..<frameCount {
        let t = Double(frame) / Double(sampleRate)
        let sample = Int16(sin(2.0 * .pi * 440.0 * t) * 12_000.0)
        for _ in 0..<channels {
            appendLE(sample)
        }
    }
    try wav.write(to: url)
}
