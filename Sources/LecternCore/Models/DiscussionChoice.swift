/// Which discussion sections a course shows: all of them, none, or one.
public enum DiscussionChoice: Sendable, Hashable {
    /// Every discussion section.
    case all
    /// No discussion sections; lectures only.
    case none
    /// One discussion section, by its three-digit number.
    case section(String)
}

/// Encodes as a single string: `all`, `none`, or the section number.
extension DiscussionChoice: Codable {
    /// Decodes the single-string form.
    public init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        switch value {
        case "all": self = .all
        case "none": self = .none
        default: self = .section(value)
        }
    }

    /// Encodes the single-string form.
    public func encode(to encoder: any Encoder) throws {
        let value = switch self {
        case .all: "all"
        case .none: "none"
        case .section(let number): number
        }
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}
