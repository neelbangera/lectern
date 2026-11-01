import Foundation

/// An instructor's slide deck from the course's Drive folder, mapped to lecture numbers.
public struct SlideDeck: Codable, Sendable, Hashable {
    /// Google Drive file id.
    public var driveFileID: String
    /// Drive modified time, used to notice new versions.
    public var modifiedTime: Date
    /// Lecture numbers the deck covers, such as `7...8`.
    public var lectures: ClosedRange<Int>
    /// Path of the local PDF copy.
    public var pdfPath: String
    /// Path of the extracted text, once extracted.
    public var textPath: String?
    /// Topic from the deck, or nil when unknown.
    public var topic: String?

    /// Creates a slide deck.
    public init(
        driveFileID: String,
        modifiedTime: Date,
        lectures: ClosedRange<Int>,
        pdfPath: String,
        textPath: String? = nil,
        topic: String? = nil
    ) {
        self.driveFileID = driveFileID
        self.modifiedTime = modifiedTime
        self.lectures = lectures
        self.pdfPath = pdfPath
        self.textPath = textPath
        self.topic = topic
    }
}
