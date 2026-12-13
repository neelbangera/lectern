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

private actor FakeUvInstaller: UvInstalling {
    private(set) var callCount = 0
    private let result: Result<URL, Error>

    init(url: URL) {
        self.result = .success(url)
    }

    init(error: Error) {
        self.result = .failure(error)
    }

    func ensureInstalled() async throws -> URL {
        callCount += 1
        return try result.get()
    }
}

@Test func parsesSegmentsAndTagsThemAsParakeet() async throws {
    let tools = try makeToolFolder(["uv"])
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: tools); try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner(written: helperJSON)
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: [tools.path]), installer: nil)

    let segments = try await transcriber.transcribe(audio, into: folder)

    #expect(segments == [
        TranscriptSegment(start: 0.0, end: 4.5, text: "alpha beta", source: .parakeet),
        TranscriptSegment(start: 4.5, end: 9.25, text: "gamma", source: .parakeet),
    ])
}

@Test func runsUvWithManagedPythonScriptAndPathsAsArguments() async throws {
    let tools = try makeToolFolder(["uv"])
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: tools); try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner(written: helperJSON)
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: [tools.path]), installer: nil, timeout: 77)

    _ = try await transcriber.transcribe(audio, into: folder)

    let calls = await runner.calls
    #expect(calls == [
        ScriptedRunner.Call(
            executable: "uv",
            arguments: ["run", "--managed-python", script.path, audio.path, folder.appending(path: "parakeet.json").path],
            timeout: 77
        ),
    ])
}

@Test func autoInstallsUvWhenNotPresentOnPath() async throws {
    let managed = try makeToolFolder(["uv"])
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: managed); try? FileManager.default.removeItem(at: folder) }
    let installedUV = managed.appending(path: "uv")
    let installer = FakeUvInstaller(url: installedUV)
    let runner = ScriptedRunner(written: helperJSON)
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: []), installer: installer)

    let segments = try await transcriber.transcribe(audio, into: folder)

    #expect(await installer.callCount == 1)
    #expect(segments.count == 2)
    #expect(await runner.calls.first?.executable == "uv")
}

@Test func skipsInstallerWhenUvIsAlreadyFound() async throws {
    let tools = try makeToolFolder(["uv"])
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: tools); try? FileManager.default.removeItem(at: folder) }
    let installer = FakeUvInstaller(error: AudioError.failed(stage: "install-uv", status: -1, detail: "should not run"))
    let runner = ScriptedRunner(written: helperJSON)
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: [tools.path]), installer: installer)

    _ = try await transcriber.transcribe(audio, into: folder)

    #expect(await installer.callCount == 0)
}

@Test func missingUVWithNoInstallerFailsBeforeAnyProcessRuns() async throws {
    let folder = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let runner = ScriptedRunner(written: helperJSON)
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: []), installer: nil)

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
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: [tools.path]), installer: nil)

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
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: [tools.path]), installer: nil)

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
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: [tools.path]), installer: nil)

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
    let transcriber = ParakeetTranscriber(script: script, runner: runner, tools: ToolLocator(directories: [tools.path]), installer: nil)

    let error = await #expect(throws: AudioError.self) {
        try await transcriber.transcribe(audio, into: folder)
    }

    #expect(error == .badTranscript)
}

@Test func uvInstallerVerifiesSHA256ExtractsAtomicallyAndReusesInstalledBinary() async throws {
    let staging = try makeScratchFolder()
    let destination = try makeScratchFolder()
    defer {
        try? FileManager.default.removeItem(at: staging)
        try? FileManager.default.removeItem(at: destination)
    }

    // Build a real .tar.gz containing uv-test/uv using /usr/bin/tar.
    let pkgDir = staging.appending(path: "uv-test", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: pkgDir, withIntermediateDirectories: true)
    let fakeBinary = pkgDir.appending(path: "uv")
    try Data("#!/bin/sh\necho ok\n".utf8).write(to: fakeBinary)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fakeBinary.path)

    let tarball = staging.appending(path: "uv-test.tar.gz")
    let tarEnd = try await SubprocessRunner().run(
        URL(fileURLWithPath: "/usr/bin/tar"),
        arguments: ["-czf", tarball.path, "-C", staging.path, "uv-test"],
        timeout: 30
    )
    #expect(tarEnd == .exited(status: 0, stderr: ""))
    let archiveBytes = try Data(contentsOf: tarball)
    let digest = UvInstaller.sha256Hex(of: archiveBytes)

    actor Counter {
        var downloads = 0
        func bump() { downloads += 1 }
    }
    let counter = Counter()
    let asset = UvInstaller.ReleaseAsset(
        version: "0.0.0-test",
        url: URL(string: "https://example.test/uv-test.tar.gz")!,
        sha256: digest,
        binaryRelativePath: "uv-test/uv"
    )
    let installer = UvInstaller(
        destinationDirectory: destination,
        asset: asset,
        download: { _ in
            await counter.bump()
            return archiveBytes
        }
    )

    let first = try await installer.ensureInstalled()
    let second = try await installer.ensureInstalled()

    #expect(first == destination.appending(path: "uv"))
    #expect(second == first)
    #expect(FileManager.default.isExecutableFile(atPath: first.path))
    #expect(await counter.downloads == 1)
}

@Test func uvInstallerRejectsMismatchedSHA256() async throws {
    let destination = try makeScratchFolder()
    defer { try? FileManager.default.removeItem(at: destination) }

    let asset = UvInstaller.ReleaseAsset(
        version: "0.0.0-test",
        url: URL(string: "https://example.test/uv-test.tar.gz")!,
        sha256: String(repeating: "0", count: 64),
        binaryRelativePath: "uv-test/uv"
    )
    let installer = UvInstaller(
        destinationDirectory: destination,
        asset: asset,
        download: { _ in Data("tampered bytes".utf8) }
    )

    let error = await #expect(throws: AudioError.self) {
        try await installer.ensureInstalled()
    }

    #expect(error == .failed(stage: "install-uv", status: -1, detail: "Downloaded uv failed SHA-256 verification"))
    #expect(!FileManager.default.fileExists(atPath: destination.appending(path: "uv").path))
}
