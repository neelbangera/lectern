import Foundation

/// A file in a Drive folder, as slide sync sees it.
public struct DriveFile: Hashable, Sendable {
    /// Google Drive file id.
    public let id: String
    /// File name as Drive shows it.
    public let name: String
    /// MIME type, such as `application/pdf`.
    public let mimeType: String
    /// Drive modified time, used to notice new versions.
    public let modifiedTime: Date

    /// Creates a Drive file value.
    public init(id: String, name: String, mimeType: String, modifiedTime: Date) {
        self.id = id
        self.name = name
        self.mimeType = mimeType
        self.modifiedTime = modifiedTime
    }
}

/// The Drive calls slide sync needs. T-20 implements it on the Drive API; tests use a fake.
public protocol DriveClient: Sendable {
    /// Lists the files directly inside a folder.
    func listFiles(inFolder folderID: String) async throws -> [DriveFile]
    /// Writes a file's content to `destination`. Native Google Slides arrive as PDF.
    func download(_ file: DriveFile, to destination: URL) async throws
}

/// How slide sync handles a Drive file, from its MIME type or name.
enum DeckFileKind: Equatable {
    /// A PDF, or a native Google Slides file that the client exports as PDF.
    case pdf
    /// A PowerPoint file that needs converting to PDF.
    case powerPoint
    /// Anything else, such as a subfolder or a Keynote file.
    case unsupported

    /// Classifies `file` by MIME type, falling back to a `.ppt` or `.pptx` name.
    init(_ file: DriveFile) {
        switch file.mimeType {
        case "application/pdf", "application/vnd.google-apps.presentation":
            self = .pdf
        case "application/vnd.openxmlformats-officedocument.presentationml.presentation",
             "application/vnd.ms-powerpoint":
            self = .powerPoint
        default:
            let name = file.name.lowercased()
            self = name.hasSuffix(".pptx") || name.hasSuffix(".ppt") ? .powerPoint : .unsupported
        }
    }
}
