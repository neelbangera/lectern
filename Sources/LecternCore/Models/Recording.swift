import Foundation

/// One Leccap recording of a class session, with its derived naming and transcript state.
public struct Recording: Codable, Sendable, Hashable {
    /// Leccap recording id.
    public var id: Int
    /// Leccap player key (`rk`) used in player links.
    public var playerKey: String
    /// Canvas id of the course the recording belongs to.
    public var courseID: Int
    /// Title as Leccap has it.
    public var rawTitle: String
    /// Leccap's `fileUnder` label, such as `Lecture - 001`.
    public var fileUnder: String?
    /// When the session started.
    public var start: Date
    /// Length in seconds.
    public var duration: TimeInterval
    /// Lecture or discussion.
    public var kind: RecordingKind
    /// Three-digit lecture or discussion section, or nil when `fileUnder` gives none.
    public var section: String?
    /// Whether the title or length marks it as junk (disregard, empty, very short).
    public var isJunk: Bool
    /// Whether the user hid it.
    public var isHidden: Bool
    /// Lecture or discussion number, or nil for junk.
    public var number: Int?
    /// Topic from the title or a slide deck, or nil when unknown.
    public var topic: String?
    /// Display name the owner set; it overrides the derived name and survives refreshes.
    public var renameOverride: String?
    /// Leccap's `captionStatus`, such as `ready` or `processing`.
    public var captionStatus: String?
    /// How far the transcript has got.
    public var transcriptState: TranscriptState

    /// Creates a recording.
    public init(
        id: Int,
        playerKey: String,
        courseID: Int,
        rawTitle: String,
        fileUnder: String? = nil,
        start: Date,
        duration: TimeInterval,
        kind: RecordingKind,
        section: String? = nil,
        isJunk: Bool = false,
        isHidden: Bool = false,
        number: Int? = nil,
        topic: String? = nil,
        renameOverride: String? = nil,
        captionStatus: String? = nil,
        transcriptState: TranscriptState = .none
    ) {
        self.id = id
        self.playerKey = playerKey
        self.courseID = courseID
        self.rawTitle = rawTitle
        self.fileUnder = fileUnder
        self.start = start
        self.duration = duration
        self.kind = kind
        self.section = section
        self.isJunk = isJunk
        self.isHidden = isHidden
        self.number = number
        self.topic = topic
        self.renameOverride = renameOverride
        self.captionStatus = captionStatus
        self.transcriptState = transcriptState
    }
}

/// Whether a recording is a lecture or a discussion section meeting.
public enum RecordingKind: String, Codable, Sendable, Hashable {
    case lecture, discussion
}

/// How far a recording's transcript has got: none, a temporary draft, or final.
public enum TranscriptState: String, Codable, Sendable, Hashable {
    case none, temporary, `final`
}
