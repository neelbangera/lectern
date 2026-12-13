import Foundation
@testable import LecternTranscripts

/// Records each call and answers with scripted ends, so tests need neither ffmpeg nor Parakeet.
actor ScriptedRunner: ProcessRunning {
    /// One call to `run`, with the executable's file name.
    struct Call: Sendable, Equatable {
        let executable: String
        let arguments: [String]
        let timeout: TimeInterval
    }

    private(set) var calls: [Call] = []
    private var ends: [ProcessEnd]
    private let written: Data?

    /// Returns `ends` in order, repeating the last. When `written` is set, the fake writes it to the last argument, which is the helper's output path.
    init(ends: [ProcessEnd] = [.exited(status: 0, stderr: "")], written: Data? = nil) {
        self.ends = ends
        self.written = written
    }

    func run(_ executable: URL, arguments: [String], timeout: TimeInterval) async throws -> ProcessEnd {
        calls.append(Call(executable: executable.lastPathComponent, arguments: arguments, timeout: timeout))
        if let written, let path = arguments.last {
            try written.write(to: URL(fileURLWithPath: path))
        }
        return ends.count > 1 ? ends.removeFirst() : ends[0]
    }
}

/// A new empty folder under the system temporary directory. The test removes it.
func makeScratchFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

/// A new folder holding empty executables named `names`, so `ToolLocator` finds them.
func makeToolFolder(_ names: [String]) throws -> URL {
    let folder = try makeScratchFolder()
    for name in names {
        FileManager.default.createFile(
            atPath: folder.appending(path: name).path,
            contents: nil,
            attributes: [.posixPermissions: 0o755]
        )
    }
    return folder
}

/// Records each download and writes an empty file, or throws `error`.
actor FakeTrackDownload: AudioTrackDownloading {
    private(set) var calls: [URL] = []
    private let error: (any Error)?

    init(error: (any Error)? = nil) {
        self.error = error
    }

    func download(_ source: URL, to file: URL) async throws {
        calls.append(source)
        if let error { throw error }
        FileManager.default.createFile(atPath: file.path, contents: nil)
    }
}
