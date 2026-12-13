import CryptoKit
import Foundation

/// Ensures a standalone `uv` binary is available for running the Parakeet transcription helper.
public protocol UvInstalling: Sendable {
    /// Returns the URL of an executable `uv` binary, downloading and verifying it if needed.
    func ensureInstalled() async throws -> URL
}

/// Downloads a pinned, SHA-256-verified standalone `uv` binary into Lectern's Application Support bin folder on first use.
/// No Homebrew, Python, or Xcode Command Line Tools are required.
public actor UvInstaller: UvInstalling {
    /// A pinned official Astral `uv` release tarball and its expected SHA-256 digest.
    public struct ReleaseAsset: Sendable, Equatable {
        public let version: String
        public let url: URL
        public let sha256: String
        public let binaryRelativePath: String

        public init(version: String, url: URL, sha256: String, binaryRelativePath: String) {
            self.version = version
            self.url = url
            self.sha256 = sha256
            self.binaryRelativePath = binaryRelativePath
        }

        /// Official Astral `uv` release pinned for Apple Silicon macOS.
        public static let macOSArm64 = ReleaseAsset(
            version: "0.13.15",
            url: URL(string: "https://github.com/astral-sh/uv/releases/download/0.13.15/uv-aarch64-apple-darwin.tar.gz")!,
            sha256: "fd5de59c5e2bb987ee79ecfc4176973a0ad0befa8a8833e2dbf09a17678a6c21",
            binaryRelativePath: "uv-aarch64-apple-darwin/uv"
        )

        /// Official Astral `uv` release pinned for Intel macOS.
        public static let macOSX86_64 = ReleaseAsset(
            version: "0.13.15",
            url: URL(string: "https://github.com/astral-sh/uv/releases/download/0.13.15/uv-x86_64-apple-darwin.tar.gz")!,
            sha256: "75e3ab5a3697d6dcc63c1a164d22e1737b7f3d14f81ee0a139eae6727f95def5",
            binaryRelativePath: "uv-x86_64-apple-darwin/uv"
        )

        /// The pinned asset matching this Mac's CPU architecture.
        public static var current: ReleaseAsset {
            #if arch(arm64)
            return .macOSArm64
            #else
            return .macOSX86_64
            #endif
        }
    }

    /// Shared installer so concurrent transcription jobs share a single download.
    public static let shared = UvInstaller()

    private let destinationDirectory: URL
    private let asset: ReleaseAsset
    private let download: @Sendable (URL) async throws -> Data
    private let extract: @Sendable (URL, URL) async throws -> Void
    private var inFlight: Task<URL, Error>?

    public init(
        destinationDirectory: URL = ToolLocator.managedBinDirectory,
        asset: ReleaseAsset = .current,
        download: (@Sendable (URL) async throws -> Data)? = nil,
        extract: (@Sendable (URL, URL) async throws -> Void)? = nil
    ) {
        self.destinationDirectory = destinationDirectory
        self.asset = asset
        self.download = download ?? UvInstaller.defaultDownload
        self.extract = extract ?? UvInstaller.defaultExtract
    }

    /// Returns `<destinationDirectory>/uv`, downloading, verifying, and extracting it atomically if not already installed.
    public func ensureInstalled() async throws -> URL {
        let installed = destinationDirectory.appending(path: "uv")
        if FileManager.default.isExecutableFile(atPath: installed.path) {
            return installed
        }
        if let existing = inFlight {
            return try await existing.value
        }

        let destinationDirectory = self.destinationDirectory
        let asset = self.asset
        let download = self.download
        let extract = self.extract
        let task = Task<URL, Error> {
            try await Self.install(
                asset: asset,
                into: destinationDirectory,
                download: download,
                extract: extract
            )
        }
        inFlight = task
        defer { inFlight = nil }
        return try await task.value
    }

    /// Computes lowercase hex SHA-256 of `data`.
    public static func sha256Hex(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func install(
        asset: ReleaseAsset,
        into destinationDirectory: URL,
        download: @Sendable (URL) async throws -> Data,
        extract: @Sendable (URL, URL) async throws -> Void
    ) async throws -> URL {
        let archiveData: Data
        do {
            archiveData = try await download(asset.url)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            let detail = (error as? URLError).map { "URL error \($0.code.rawValue)" } ?? "Couldn't download uv"
            throw AudioError.failed(stage: "install-uv", status: -1, detail: detail)
        }

        let actualDigest = sha256Hex(of: archiveData)
        guard actualDigest.caseInsensitiveCompare(asset.sha256) == .orderedSame else {
            throw AudioError.failed(stage: "install-uv", status: -1, detail: "Downloaded uv failed SHA-256 verification")
        }

        let tempRoot = FileManager.default.temporaryDirectory
            .appending(path: "lectern-uv-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let archiveFile = tempRoot.appending(path: "uv.tar.gz")
        let extractDir = tempRoot.appending(path: "extract", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
        try archiveData.write(to: archiveFile, options: .atomic)

        try await extract(archiveFile, extractDir)

        let extractedBinary = extractDir.appending(path: asset.binaryRelativePath)
        guard FileManager.default.fileExists(atPath: extractedBinary.path) else {
            throw AudioError.failed(stage: "install-uv", status: -1, detail: "Downloaded archive didn't contain uv")
        }

        try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
        let staged = destinationDirectory.appending(path: ".uv-\(UUID().uuidString)")
        let final = destinationDirectory.appending(path: "uv")
        defer { try? FileManager.default.removeItem(at: staged) }

        try FileManager.default.copyItem(at: extractedBinary, to: staged)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: staged.path)
        guard rename(staged.path, final.path) == 0 else {
            throw AudioError.failed(stage: "install-uv", status: errno, detail: "Couldn't move uv into place")
        }
        return final
    }

    private static func defaultDownload(_ url: URL) async throws -> Data {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 300
        let session = URLSession(configuration: config)
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    private static func defaultExtract(_ archive: URL, into directory: URL) async throws {
        let tar = URL(fileURLWithPath: "/usr/bin/tar")
        let end = try await SubprocessRunner().run(
            tar,
            arguments: ["-xzf", archive.path, "-C", directory.path],
            timeout: 60
        )
        try end.requireSuccess(stage: "install-uv")
    }
}
