/// A piece of transcript text with its timing.
public struct TranscriptSegment: Codable, Sendable, Hashable {
    /// Seconds into the recording where the text starts.
    public var start: Double
    /// Seconds where the text ends, when known.
    public var end: Double?
    /// Transcript text.
    public var text: String
    /// Which engine produced the text.
    public var source: TranscriptSource
    /// Edits that cleanup made to this segment, for review.
    public var changes: [String]

    /// Creates a transcript segment.
    public init(
        start: Double,
        end: Double? = nil,
        text: String,
        source: TranscriptSource,
        changes: [String] = []
    ) {
        self.start = start
        self.end = end
        self.text = text
        self.source = source
        self.changes = changes
    }
}

/// Which engine produced a transcript segment.
public enum TranscriptSource: String, Codable, Sendable, Hashable {
    /// Leccap's own captions.
    case leccap
    /// The local Parakeet transcriber.
    case parakeet
}
