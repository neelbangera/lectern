import Foundation

/// What a migration item is: a lecture or discussion transcript, a slide deck, a reading, a note, or something else.
public enum MigrationKind: String, Sendable, Hashable, CaseIterable {
    /// A lecture transcript.
    case lecture
    /// A discussion transcript.
    case discussion
    /// A lecture slide deck.
    case slides
    /// A discussion slide deck.
    case discussionSlides
    /// A reading PDF.
    case reading
    /// A note file.
    case note
    /// Anything else, such as repository tooling or a course folder that doesn't exist.
    case other
}

/// Whether an item migrates cleanly. Anything but `ready` carries the reasons for the owner to check.
public enum MigrationStatus: Sendable, Hashable {
    /// Matched and planned as it is.
    case ready
    /// Planned, but the owner should check the reasons, such as a discussion with no section.
    case ambiguous(String)
    /// Planned, but nothing pairs with it, such as a slide deck with no transcript.
    case unmatched(String)
    /// Not planned, for the reason given.
    case skipped(String)

    /// The same status with `reason` added. A ready item becomes ambiguous, and a skipped item stays skipped.
    func adding(_ reason: String) -> MigrationStatus {
        switch self {
        case .ready:
            return .ambiguous(reason)
        case .ambiguous(let text):
            return .ambiguous(text + "; " + reason)
        case .unmatched(let text):
            return .unmatched(text + "; " + reason)
        case .skipped:
            return self
        }
    }
}

/// One old file, or one lecture or discussion built from two, and where it goes in the library.
public struct MigrationItem: Sendable, Hashable {
    /// Course code, such as `DEMO 301`, or empty for files outside the course folders.
    public var course: String
    /// What the item is.
    public var kind: MigrationKind
    /// Old paths in `lecture-transcripts`, such as `demo301/001.md`. A transcript lists its plain copy and its timestamped copy.
    public var sources: [String]
    /// Path in the library, or nil when the item isn't migrated.
    public var destination: String?
    /// Whether the item is ready, and why not when it isn't.
    public var status: MigrationStatus

    /// Creates an item.
    public init(course: String, kind: MigrationKind, sources: [String], destination: String?, status: MigrationStatus) {
        self.course = course
        self.kind = kind
        self.sources = sources
        self.destination = destination
        self.status = status
    }
}

/// A file that the write step creates in the library.
public struct MigrationFile: Sendable, Hashable {
    /// Library path, such as `fall-2026/demo301/lectures/01-intro.md`.
    public var path: String
    /// Where the bytes come from.
    public var content: Content

    /// Creates a file to write at `path`.
    public init(path: String, content: Content) {
        self.path = path
        self.content = content
    }

    /// Where a file's bytes come from.
    public enum Content: Sendable, Hashable {
        /// Text the planner made, such as a transcript or an index.
        case text(String)
        /// A copy of an old file, such as a slide PDF or a reading.
        case copy(URL)
        /// Slide text, extracted from the PDF at this URL by the extractor given to `write(to:slideText:)`.
        case slideText(URL)
    }
}

/// Reads the text of a slide deck's PDF. The app supplies one, because LecternLibrary can't depend on LecternSlides.
public typealias SlideTextExtractor = @Sendable (URL) throws -> String

/// Why a migration step couldn't run. `write(to:slideText:)` throws before it writes anything.
public enum MigrationError: Error, Equatable {
    /// The old folder doesn't exist.
    case missingSource(String)
    /// A file the write step would create already exists, or two planned files share a path.
    case alreadyExists(String)
}
