import LecternCore

/// Choices the owner makes per course on this Mac: which discussion sections to keep, and the slide folder.
public struct CourseSettings: Sendable, Hashable {
    /// Which discussion sections are shown, processed, and published.
    public var discussionChoice: DiscussionChoice
    /// Google Drive folder id holding the instructor's slide decks, or nil until it is set.
    public var slideFolderID: String?

    /// Creates course settings; by default every discussion is kept and no slide folder is set.
    public init(discussionChoice: DiscussionChoice = .all, slideFolderID: String? = nil) {
        self.discussionChoice = discussionChoice
        self.slideFolderID = slideFolderID
    }
}

extension CourseSettings {
    /// Settings from their stored columns; a missing choice means the default.
    init(storedChoice: String?, slideFolderID: String?) {
        let choice = switch storedChoice ?? "all" {
        case "none": DiscussionChoice.none
        case "all": DiscussionChoice.all
        case let number: DiscussionChoice.section(number)
        }
        self.init(discussionChoice: choice, slideFolderID: slideFolderID)
    }

    /// The discussion choice as stored: `all`, `none`, or the section number.
    var storedChoice: String {
        switch discussionChoice {
        case .all: "all"
        case .none: "none"
        case .section(let number): number
        }
    }
}
