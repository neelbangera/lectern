/// A Leccap or Canvas response whose shape the parsers can't use.
public enum LeccapParseError: Error, Sendable, Equatable {
    /// The page has no `var recordings = [...]` list, so it is probably not a course site.
    case missingRecordings
    /// The product response has no media product to play.
    case missingProduct
    /// A field or URL needed for the result is missing or unusable.
    case malformed(String)
}
