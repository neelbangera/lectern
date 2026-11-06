/// A recording with the naming rules applied. Junk recordings have no number, topic, or names.
public struct NamedRecording: Sendable, Hashable {
    /// Leccap recording id.
    public var id: Int
    /// Lecture or discussion, from `fileUnder` (or the title when `fileUnder` says nothing).
    public var kind: RecordingKind
    /// Three-digit section such as `012`, or nil when `fileUnder` doesn't give one.
    public var section: String?
    /// Whether the title marks it as junk.
    public var isJunk: Bool
    /// Lecture or discussion number, or nil for junk and for extras such as a review session, which a numbered course leaves out of its sequence.
    public var number: Int?
    /// Title topic, else the slide deck's topic, else `Untitled`; nil for junk.
    public var topic: String?
    /// Instructor named after the topic in the title, or nil.
    public var instructor: String?
    /// `EECS 484 · Lecture 05 · Topic`, `EECS 484 · Midterm Review` for an extra, or the owner's rename; nil for junk.
    public var displayName: String?
    /// `Tue Sep 15 · Almomani` for lectures, `Fri Sep 11 · Section 012` for discussions; nil for junk.
    public var subtitle: String?
    /// Library id such as `eecs484/fall-2026/lecture/005`; nil for junk, extras, or a discussion without a section.
    public var libraryID: String?

    /// Creates a named recording.
    public init(
        id: Int,
        kind: RecordingKind,
        section: String? = nil,
        isJunk: Bool = false,
        number: Int? = nil,
        topic: String? = nil,
        instructor: String? = nil,
        displayName: String? = nil,
        subtitle: String? = nil,
        libraryID: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.section = section
        self.isJunk = isJunk
        self.number = number
        self.topic = topic
        self.instructor = instructor
        self.displayName = displayName
        self.subtitle = subtitle
        self.libraryID = libraryID
    }
}
