import Foundation
import LecternCore

/// A slide deck that sync stored for one Drive file. It is kept even when its name doesn't map to a lecture.
public struct SlideDeckRecord: Codable, Sendable, Hashable {
    /// Google Drive file id.
    public var driveFileID: String
    /// File name as Drive shows it, used to notice renames.
    public var fileName: String
    /// Drive modified time of the copy stored here.
    public var modifiedTime: Date
    /// Standard file name without extension, such as `06-relational-algebra`.
    public var stem: String
    /// Lecture numbers the deck covers, or nil when the name has no lecture.
    public var lectures: ClosedRange<Int>?
    /// Discussion number such as `1` or `5.5`, or nil when the name has none.
    public var discussion: Double?
    /// First slide's title, or nil when slide 1 has no text.
    public var topic: String?
    /// Path of the local PDF copy.
    public var pdfPath: String
    /// Path of the extracted Markdown.
    public var textPath: String
    /// Why the name needs the owner's check, or nil when it mapped cleanly.
    public var nameIssue: DeckNameIssue?

    /// Creates a deck record.
    public init(
        driveFileID: String,
        fileName: String,
        modifiedTime: Date,
        stem: String,
        lectures: ClosedRange<Int>?,
        discussion: Double?,
        topic: String?,
        pdfPath: String,
        textPath: String,
        nameIssue: DeckNameIssue?
    ) {
        self.driveFileID = driveFileID
        self.fileName = fileName
        self.modifiedTime = modifiedTime
        self.stem = stem
        self.lectures = lectures
        self.discussion = discussion
        self.topic = topic
        self.pdfPath = pdfPath
        self.textPath = textPath
        self.nameIssue = nameIssue
    }

    /// The `LecternCore` deck for a lecture deck, or nil when the deck covers no lecture.
    public var lectureDeck: SlideDeck? {
        guard let lectures else { return nil }
        return SlideDeck(
            driveFileID: driveFileID,
            modifiedTime: modifiedTime,
            lectures: lectures,
            pdfPath: pdfPath,
            textPath: textPath,
            topic: topic
        )
    }
}

/// Why a deck's file name needs the owner's check. The deck is still kept and reported.
public enum DeckNameIssue: String, Codable, Sendable, Hashable {
    /// The name has no lecture or discussion number, such as `midterm-review.pdf`.
    case notMapped
    /// The name starts with three digits and no `lec`, so it reads as discussion 5 for `005`.
    case ambiguousNumber
    /// The topic is an abbreviation and slide 1 has no title to replace it.
    case noTitle
}

/// Reads and saves the deck records for each Drive folder. The app implements it on its database.
public protocol SlideDeckStore: Sendable {
    /// The saved records for a Drive folder, including decks whose files have left Drive.
    func decks(inFolder folderID: String) async throws -> [SlideDeckRecord]
    /// Replaces the saved records for a Drive folder.
    func saveDecks(_ decks: [SlideDeckRecord], inFolder folderID: String) async throws
}
