import LecternCore

/// A cleaned transcript: its segments, its change list, and the Markdown file fix_transcript.py writes.
public struct CleanedTranscript: Sendable {
    /// The segments left after the repeat filter, each with the change lines that touched it.
    public let segments: [TranscriptSegment]
    /// One line per change, in fix_transcript.py's order: loops first, then corrections and terms row by row.
    public let changes: [String]

    /// The cleaned file: a heading, then one `[mm:ss] text` row per segment.
    public var markdown: String {
        "## Timestamped transcript (Leccap, with Lectern's fixes)\n\n"
            + segments.map { "[\(RepeatFilter.clock($0.start))] \($0.text)" }.joined(separator: "\n")
            + "\n"
    }
}

/// Transcript cleanup as fix_transcript.py runs it: the repeat filter, then corrections and the vocabulary check.
public enum TranscriptCleanup {
    /// Cleans segments against a course's context. Reads and writes no files.
    public static func clean(_ segments: [TranscriptSegment], context: CleanupContext) -> CleanedTranscript {
        let (looped, loopChanges) = RepeatFilter.apply(to: segments)
        var cleaned = looped
        var changes = loopChanges
        for index in cleaned.indices {
            let stamp = RepeatFilter.clock(cleaned[index].start)
            let (text, rowChanges) = context.correct(cleaned[index].text, stamp: stamp)
            cleaned[index].text = text
            cleaned[index].changes += rowChanges
            changes += rowChanges
        }
        return CleanedTranscript(segments: cleaned, changes: changes)
    }
}
