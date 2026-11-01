import Foundation
import LecternCore
import Testing
@testable import LecternTranscripts

// Made-up helper output. Real transcript text never goes in tests.
private let helperJSON = Data("""
{"segments": [
  {"start": 0.0, "end": 4.5, "text": "alpha beta", "words": [{"start": 0.0, "end": 0.5, "word": "alpha"}]},
  {"start": 4.5, "end": 9.25, "text": "gamma", "words": []}
]}
""".utf8)

private let script = URL(fileURLWithPath: "/tmp/made-up/tools/parakeet/transcribe.py")
private let audio = URL(fileURLWithPath: "/tmp/made-up/speech.m4a")

@Test func parsesSegmentsAndTagsThemAsParakeet() async throws {
    let tools = try makeToolFolder(["uv"])
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: tools); try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner(written: helperJSON)
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: [tools.path]))

    let segments = try await transcriber.transcribe(audio, into: folder)

    #expect(segments == [
        TranscriptSegment(start: 0.0, end: 4.5, text: "alpha beta", source: .parakeet),
        TranscriptSegment(start: 4.5, end: 9.25, text: "gamma", source: .parakeet),
    ])
}

@Test func runsUvWithTheScriptAndPathsAsArguments() async throws {
    let tools = try makeToolFolder(["uv"])
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: tools); try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner(written: helperJSON)
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: [tools.path]), timeout: 77)

    _ = try await transcriber.transcribe(audio, into: folder)

    let calls = await runner.calls
    #expect(calls == [
        ScriptedRunner.Call(
            executable: "uv",
            arguments: ["run", script.path, audio.path, folder.appending(path: "parakeet.json").path],
            timeout: 77
        ),
    ])
}

@Test func missingUVFailsBeforeAnyProcessRuns() async throws {
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner(written: helperJSON)
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: []))

    let error = await #expect(throws: AudioError.self) {
        try await transcriber.transcribe(audio, into: folder)
    }

    #expect(error == .toolMissing("uv"))
    let calls = await runner.calls
    #expect(calls.isEmpty)
}

@Test func helperFailureNamesTheTranscribeStage() async throws {
    let tools = try makeToolFolder(["uv"])
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: tools); try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner(ends: [.exited(status: 1, stderr: "error: transcription failed: made-up cause")])
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: [tools.path]))

    let error = await #expect(throws: AudioError.self) {
        try await transcriber.transcribe(audio, into: folder)
    }

    #expect(error == .failed(stage: "transcribe", status: 1, detail: "error: transcription failed: made-up cause"))
}

@Test func timedOutHelperIsReported() async throws {
    let tools = try makeToolFolder(["uv"])
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: tools); try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner(ends: [.timedOut])
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: [tools.path]))

    let error = await #expect(throws: AudioError.self) {
        try await transcriber.transcribe(audio, into: folder)
    }

    #expect(error == .timedOut(stage: "transcribe"))
}

@Test func notJSONIsABadTranscript() async throws {
    let tools = try makeToolFolder(["uv"])
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: tools); try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner(written: Data("not json".utf8))
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: [tools.path]))

    let error = await #expect(throws: AudioError.self) {
        try await transcriber.transcribe(audio, into: folder)
    }

    #expect(error == .badTranscript)
}

@Test func helperThatExitsCleanlyWithoutOutputIsABadTranscript() async throws {
    let tools = try makeToolFolder(["uv"])
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: tools); try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner()
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: [tools.path]))

    let error = await #expect(throws: AudioError.self) {
        try await transcriber.transcribe(audio, into: folder)
    }

    #expect(error == .badTranscript)
}
