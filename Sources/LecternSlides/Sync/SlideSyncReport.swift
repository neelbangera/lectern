import Foundation

/// Why a sync or one Drive file failed. Each case has fixed text, so no URL or token can reach a job's error.
public enum SlideSyncError: Error, Equatable, Sendable, LocalizedError {
    /// The Drive folder couldn't be listed.
    case listingFailed
    /// Saved deck records couldn't be read or written.
    case storeFailed
    /// The local slide folder couldn't be created or written.
    case storageFailed
    /// The file isn't a PDF, Google Slides file, or PowerPoint file.
    case unsupportedType
    /// The file is PowerPoint and LibreOffice isn't installed.
    case converterMissing
    /// The file couldn't be downloaded or exported.
    case downloadFailed
    /// LibreOffice couldn't convert the PowerPoint file.
    case conversionFailed
    /// The PDF can't be opened or has no readable pages.
    case unreadablePDF
    /// The PDF is password protected.
    case lockedPDF

    /// The fixed message for this error, safe to store as a job's error text.
    public var errorDescription: String? {
        switch self {
        case .listingFailed: return "The Drive folder couldn't be listed."
        case .storeFailed: return "Saved slide records couldn't be read or written."
        case .storageFailed: return "The local slide folder couldn't be written."
        case .unsupportedType: return "The file isn't a PDF, Google Slides, or PowerPoint file."
        case .converterMissing: return "LibreOffice isn't installed, so the PowerPoint file wasn't converted."
        case .downloadFailed: return "The file couldn't be downloaded from Drive."
        case .conversionFailed: return "LibreOffice couldn't convert the PowerPoint file."
        case .unreadablePDF: return "The PDF couldn't be read."
        case .lockedPDF: return "The PDF is password protected."
        }
    }
}

/// One Drive file that wasn't synced this time. It is retried on the next sync.
public struct SlideSyncIssue: Equatable, Sendable {
    /// File name as Drive shows it.
    public var fileName: String
    /// What went wrong.
    public var error: SlideSyncError

    /// Creates an issue for one file.
    public init(fileName: String, error: SlideSyncError) {
        self.fileName = fileName
        self.error = error
    }
}

/// What one sync of a Drive folder did, for the caller to act on.
public struct SlideSyncReport: Equatable, Sendable {
    /// Decks downloaded or updated in this sync. Run the vocabulary refresh and topic fill-in when this isn't empty.
    public var changedDecks: [SlideDeckRecord] = []
    /// Stored decks, changed or not, whose names need the owner's check.
    public var needsReview: [SlideDeckRecord] = []
    /// Stored decks whose Drive files are gone. Their local copies are kept.
    public var removedFromDrive: [SlideDeckRecord] = []
    /// Files that failed or were skipped. Each is retried on the next sync.
    public var issues: [SlideSyncIssue] = []

    /// Creates an empty report.
    public init() {}
}
