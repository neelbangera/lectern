import Foundation

/// A recording as Leccap lists it, before any naming rules are applied.
public struct RawRecording: Sendable, Hashable {
    /// Leccap recording id.
    public var id: Int
    /// Title as Leccap has it.
    public var title: String
    /// When the session started, from Leccap's timestamp.
    public var start: Date
    /// Leccap's `fileUnder` label, such as `Lecture - 001` or `TEST 202 011`.
    public var fileUnder: String?

    /// Creates a raw recording.
    public init(id: Int, title: String, start: Date, fileUnder: String? = nil) {
        self.id = id
        self.title = title
        self.start = start
        self.fileUnder = fileUnder
    }
}
