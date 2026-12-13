import Foundation
import Testing
@testable import LecternTranscripts

// Manual run on one real lecture: ffmpeg, then the Parakeet GPU job. Skipped unless both variables are set:
// LECTERN_MANUAL_AUDIO is a local audio or video file, and LECTERN_MANUAL_WORK is an empty folder that the
// caller removes afterwards. The test writes only timing and word counts to the console, never transcript text.

private let manualAudio = ProcessInfo.processInfo.environment["LECTERN_MANUAL_AUDIO"]
private let manualWork = ProcessInfo.processInfo.environment["LECTERN_MANUAL_WORK"]

@Test(.enabled(if: manualAudio != nil && manualWork != nil, "set LECTERN_MANUAL_AUDIO and LECTERN_MANUAL_WORK"))
func manualRunOnLocalLecture() async throws {
    let source = URL(fileURLWithPath: try #require(manualAudio))
    let work = URL(fileURLWithPath: try #require(manualWork), isDirectory: true)
    // #filePath is Tests/LecternTranscriptsTests/<this file>, so three levels up is the repository root.
    let root = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let script = root.appending(path: "tools/parakeet/transcribe.py")

    let speech = try await AudioFetcher().fetchSpeechAudio(from: source, into: work)
    let bytes = try FileManager.default.attributesOfItem(atPath: speech.path)[.size] as? Int ?? 0
    print("compressed bytes: \(bytes)")

    let segments = try await ParakeetTranscriber(script: script).transcribe(speech, into: work)
    print("segments: \(segments.count), words: \(segments.reduce(0) { $0 + $1.text.split(separator: " ").count })")
    for segment in segments {
        let length = (segment.end ?? segment.start) - segment.start
        guard length > 60 else { continue }
        let words = segment.text.split(separator: " ").count
        print("long segment: \(segment.start)-\(segment.end ?? -1) s, \(Int(length)) s, \(words) words")
    }
    #expect(bytes > 0)
    #expect(!segments.isEmpty)
}

private let manualAudioURL = ProcessInfo.processInfo.environment["LECTERN_MANUAL_AUDIO_URL"]

/// Fetches one real recording's audio over the network, with only its audio chunks downloaded, and prints the time and size. Skipped unless LECTERN_MANUAL_AUDIO_URL is a recording's MP4 URL. Takes about two minutes.
@Test(.enabled(if: manualAudioURL != nil, "set LECTERN_MANUAL_AUDIO_URL"), .timeLimit(.minutes(10)))
func manualAudioFetchOverNetwork() async throws {
    let source = try #require(manualAudioURL.flatMap(URL.init(string:)))
    let work = FileManager.default.temporaryDirectory.appending(path: "lectern-audio-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: work) }
    let started = ContinuousClock.now

    let speech = try await AudioFetcher().fetchSpeechAudio(from: source, into: work)

    let bytes = try FileManager.default.attributesOfItem(atPath: speech.path)[.size] as? Int ?? 0
    print("speech audio: \(bytes) bytes in \(started.duration(to: .now))")
    #expect(bytes > 0)
    #expect(!FileManager.default.fileExists(atPath: work.appending(path: "source.mp4").path))
}
