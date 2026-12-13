/// A Canvas course the user follows, with its Leccap site and Drive slide folder.
public struct Course: Codable, Sendable, Hashable {
    /// Canvas course id.
    public var id: Int
    /// Course code as Canvas shows it, such as `DEMO 301`.
    public var code: String
    /// Library slug, such as `demo301`.
    public var slug: String
    /// Term name, such as `Fall 2026`.
    public var term: String
    /// Term slug, such as `fall-2026`.
    public var termSlug: String
    /// Leccap site key for the course's recordings.
    public var sitekey: String
    /// Whether the user follows the course.
    public var isFollowed: Bool
    /// Which discussion sections are shown, processed, and published.
    public var discussionChoice: DiscussionChoice
    /// Google Drive folder id holding the instructor's slide decks.
    public var slideFolderID: String?
    /// Sections seen for this course, with their usual meeting times.
    public var sections: [CourseSection]

    /// Creates a course.
    public init(
        id: Int,
        code: String,
        slug: String,
        term: String,
        termSlug: String,
        sitekey: String,
        isFollowed: Bool,
        discussionChoice: DiscussionChoice = .all,
        slideFolderID: String? = nil,
        sections: [CourseSection] = []
    ) {
        self.id = id
        self.code = code
        self.slug = slug
        self.term = term
        self.termSlug = termSlug
        self.sitekey = sitekey
        self.isFollowed = isFollowed
        self.discussionChoice = discussionChoice
        self.slideFolderID = slideFolderID
        self.sections = sections
    }
}

/// A lecture or discussion section of a course and its usual meeting time.
public struct CourseSection: Codable, Sendable, Hashable {
    /// Three-digit section number, such as `012`.
    public var number: String
    /// Whether the section is a lecture or a discussion.
    public var kind: RecordingKind
    /// Weekdays the section usually meets, Monday first.
    public var usualWeekdays: [Weekday]
    /// Usual start time on those weekdays, in local time.
    public var usualStart: ClockTime?

    /// Creates a course section.
    public init(
        number: String,
        kind: RecordingKind = .discussion,
        usualWeekdays: [Weekday] = [],
        usualStart: ClockTime? = nil
    ) {
        self.number = number
        self.kind = kind
        self.usualWeekdays = usualWeekdays
        self.usualStart = usualStart
    }
}

/// A day of the week, Monday first.
public enum Weekday: String, Codable, Sendable, Hashable, CaseIterable {
    case monday, tuesday, wednesday, thursday, friday, saturday, sunday
}

/// A local time of day, such as 12:30.
public struct ClockTime: Codable, Sendable, Hashable {
    /// Hour on a 24-hour clock, 0 to 23.
    public var hour: Int
    /// Minute, 0 to 59.
    public var minute: Int

    /// Creates a time of day.
    public init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }
}
