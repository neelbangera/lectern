import Foundation
import Testing
@testable import LecternTranscripts

// Made-up locations only. Real recording URLs are signed and must never be written here.
private let signedURL = URL(string: "https://media.example.test/lecture.mp4?X-Amz-Signature=made-up")!

@Test func downloadThenCompressWithArgumentArrays() async throws {
    let tools = try makeToolFolder(["ffmpeg"])
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: tools); try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner()
    let fetcher = AudioFetcher(runner: runner, tools: ToolLocator(directories: [tools.path]), downloadTimeout: 111, compressTimeout: 22)

    let speech = try await fetcher.fetchSpeechAudio(from: URL(fileURLWithPath: "/tmp/made-up/lecture.mp4"), into: folder)

    let track = folder.appending(path: "audio-track.m4a").path
    let quiet = ["-nostdin", "-hide_banner", "-loglevel", "error", "-y"]
    #expect(speech == folder.appending(path: "speech.m4a"))
    let calls = await runner.calls
    #expect(calls == [
        ScriptedRunner.Call(
            executable: "ffmpeg",
            arguments: quiet + ["-i", "/tmp/made-up/lecture.mp4", "-vn", "-c:a", "copy", track],
            timeout: 111
        ),
        ScriptedRunner.Call(
            executable: "ffmpeg",
            arguments: quiet + ["-i", track, "-vn", "-ac", "1", "-c:a", "aac", "-b:a", "32k", speech.path],
            timeout: 22
        ),
    ])
}

@Test func networkSourceIsPassedAsOneArgumentWithReconnectFlags() async throws {
    let tools = try makeToolFolder(["ffmpeg"])
    defer { try? FileManager.default.removeItem(at: tools) }
    let runner = ScriptedRunner()
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let fetcher = AudioFetcher(runner: runner, tools: ToolLocator(directories: [tools.path]), trackDownload: nil)

    _ = try await fetcher.fetchSpeechAudio(from: signedURL, into: folder)

    let calls = await runner.calls
    let first = try #require(calls.first).arguments
    let index = try #require(first.firstIndex(of: "-i"))
    #expect(first[index + 1] == signedURL.absoluteString)
    #expect(first.contains("-reconnect"))
    #expect(first.contains("-vn"))
}

@Test func networkSourceIsDownloadedFirstAndReadLocally() async throws {
    let tools = try makeToolFolder(["ffmpeg"])
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: tools); try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner()
    let download = FakeTrackDownload()
    let fetcher = AudioFetcher(runner: runner, tools: ToolLocator(directories: [tools.path]), trackDownload: download)

    _ = try await fetcher.fetchSpeechAudio(from: signedURL, into: folder)

    let local = folder.appending(path: "source.mp4")
    #expect(await download.calls == [signedURL])
    let first = try #require(await runner.calls.first).arguments
    let index = try #require(first.firstIndex(of: "-i"))
    #expect(first[index + 1] == local.path)
    #expect(!first.contains("-reconnect"))
    // The local copy is removed once its audio is copied.
    #expect(!FileManager.default.fileExists(atPath: local.path))
}

@Test func unreadableLayoutFallsBackToReadingTheWholeFile() async throws {
    let tools = try makeToolFolder(["ffmpeg"])
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: tools); try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner()
    let fetcher = AudioFetcher(
        runner: runner, tools: ToolLocator(directories: [tools.path]),
        trackDownload: FakeTrackDownload(error: MP4IndexError.unsupported)
    )

    _ = try await fetcher.fetchSpeechAudio(from: signedURL, into: folder)

    let first = try #require(await runner.calls.first).arguments
    let index = try #require(first.firstIndex(of: "-i"))
    #expect(first[index + 1] == signedURL.absoluteString)
    #expect(first.contains("-reconnect"))
}

@Test func failedTrackDownloadStopsWithoutRunningFFmpeg() async throws {
    let tools = try makeToolFolder(["ffmpeg"])
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: tools); try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner()
    let fetcher = AudioFetcher(
        runner: runner, tools: ToolLocator(directories: [tools.path]),
        trackDownload: FakeTrackDownload(error: URLError(.timedOut))
    )

    let error = await #expect(throws: AudioError.self) {
        try await fetcher.fetchSpeechAudio(from: signedURL, into: folder)
    }

    #expect(error == .failed(stage: "download", status: -1, detail: "URL error \(URLError.Code.timedOut.rawValue)"))
    #expect(await runner.calls.isEmpty)
}

@Test func missingFFmpegFailsBeforeAnyProcessRuns() async throws {
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner()
    let fetcher = AudioFetcher(runner: runner, tools: ToolLocator(directories: []), trackDownload: nil)

    let error = await #expect(throws: AudioError.self) {
        try await fetcher.fetchSpeechAudio(from: signedURL, into: folder)
    }

    #expect(error == .toolMissing("ffmpeg"))
    let calls = await runner.calls
    #expect(calls.isEmpty)
}

@Test func failedDownloadReportsStatusAndLastStderrLine() async throws {
    let tools = try makeToolFolder(["ffmpeg"])
    defer { try? FileManager.default.removeItem(at: tools) }
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner(ends: [.exited(status: 1, stderr: "Input changed\n\(signedURL.absoluteString): Server returned 403 Forbidden\n")])
    let fetcher = AudioFetcher(runner: runner, tools: ToolLocator(directories: [tools.path]), trackDownload: nil)

    let error = await #expect(throws: AudioError.self) {
        try await fetcher.fetchSpeechAudio(from: signedURL, into: folder)
    }

    // The URL is removed from the detail, so the signature never reaches an error.
    #expect(error == .failed(stage: "download", status: 1, detail: "Server returned 403 Forbidden"))
    let calls = await runner.calls
    #expect(calls.count == 1)
}

@Test func failedCompressNamesTheCompressStage() async throws {
    let tools = try makeToolFolder(["ffmpeg"])
    defer { try? FileManager.default.removeItem(at: tools) }
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner(ends: [.exited(status: 0, stderr: ""), .exited(status: 2, stderr: "Conversion failed!")])
    let fetcher = AudioFetcher(runner: runner, tools: ToolLocator(directories: [tools.path]), trackDownload: nil)

    let error = await #expect(throws: AudioError.self) {
        try await fetcher.fetchSpeechAudio(from: signedURL, into: folder)
    }

    #expect(error == .failed(stage: "compress", status: 2, detail: "Conversion failed!"))
}

@Test func timedOutDownloadStopsWithoutCompressing() async throws {
    let tools = try makeToolFolder(["ffmpeg"])
    defer { try? FileManager.default.removeItem(at: tools) }
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner(ends: [.timedOut])
    let fetcher = AudioFetcher(runner: runner, tools: ToolLocator(directories: [tools.path]), trackDownload: nil)

    let error = await #expect(throws: AudioError.self) {
        try await fetcher.fetchSpeechAudio(from: signedURL, into: folder)
    }

    #expect(error == .timedOut(stage: "download"))
    let calls = await runner.calls
    #expect(calls.count == 1)
}

@Test func toolLocatorPicksTheFirstFolderWithTheExecutable() throws {
    let empty = try makeScratchFolder()
    let tools = try makeToolFolder(["ffmpeg"])
    defer { try? FileManager.default.removeItem(at: empty); try? FileManager.default.removeItem(at: tools) }

    let locator = ToolLocator(directories: [empty.path, tools.path])

    #expect(locator.locate("ffmpeg") == tools.appending(path: "ffmpeg"))
    #expect(locator.locate("uv") == nil)
}
