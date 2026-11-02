import Foundation

/// Converts PowerPoint files to PDF. Sync takes one by injection; tests use a fake.
public protocol PresentationConverter: Sendable {
    /// True when conversion can run on this Mac.
    var isAvailable: Bool { get }
    /// Writes a PDF of `source` into `directory` and returns its URL.
    func convertToPDF(_ source: URL, in directory: URL) async throws -> URL
}

/// Converts with LibreOffice's `soffice` in headless mode.
public struct LibreOfficeConverter: PresentationConverter {
    /// Seconds to wait before stopping a conversion that hangs.
    private static let timeout: TimeInterval = 300

    private let executable: URL?

    /// Uses `executable`, or the first LibreOffice install found at its usual paths.
    public init(executable: URL? = LibreOfficeConverter.installedExecutable()) {
        self.executable = executable
    }

    /// True when a LibreOffice `soffice` was found.
    public var isAvailable: Bool {
        executable != nil
    }

    /// Converts `source` to PDF in `directory` and returns the PDF's URL.
    public func convertToPDF(_ source: URL, in directory: URL) async throws -> URL {
        guard let executable else { throw SlideSyncError.converterMissing }

        let process = Process()
        process.executableURL = executable
        process.arguments = [
            "--headless", "--convert-to", "pdf",
            "--outdir", directory.path(percentEncoded: false),
            source.path(percentEncoded: false),
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        let status: Int32 = await withCheckedContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                continuation.resume(returning: -1)
                return
            }
            // LibreOffice can hang on a damaged file, so stop it after the timeout.
            DispatchQueue.global().asyncAfter(deadline: .now() + Self.timeout, execute: DispatchWorkItem {
                if process.isRunning { process.terminate() }
            })
        }

        let output = directory.appending(path: source.deletingPathExtension().lastPathComponent + ".pdf")
        guard status == 0, FileManager.default.fileExists(atPath: output.path(percentEncoded: false)) else {
            throw SlideSyncError.conversionFailed
        }
        return output
    }

    /// The first `soffice` found at the usual install paths, or nil.
    public static func installedExecutable() -> URL? {
        [
            "/Applications/LibreOffice.app/Contents/MacOS/soffice",
            "/opt/homebrew/bin/soffice",
            "/usr/local/bin/soffice",
        ]
        .first { FileManager.default.isExecutableFile(atPath: $0) }
        .map { URL(fileURLWithPath: $0) }
    }
}
