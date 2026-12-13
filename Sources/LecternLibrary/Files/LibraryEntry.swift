import Foundation
import LecternCore

/// One lecture or discussion meeting, with what its library file is written from.
public struct LibraryEntry: Sendable, Hashable {
    /// Course the meeting belongs to.
    public var course: Course
    /// Lecture or discussion.
    public var kind: RecordingKind
    /// Lecture or discussion number, such as `5`, or nil for an extra such as a review session.
    public var number: Int?
    /// Discussion section, such as `012`. A discussion without one is filed under `unsorted`.
    public var section: String?
    /// Topic, or nil to show `Untitled`.
    public var topic: String?
    /// When the session started.
    public var date: Date
    /// Length in seconds.
    public var duration: TimeInterval
    /// Instructor name, when known.
    public var instructor: String?
    /// Repository path of the slide PDF, such as `fall-2030/demo101/slides/05-graph-walks.pdf`.
    public var slidesPath: String?
    /// Repository path of the extracted slide text.
    public var slideTextPath: String?
    /// Transcript segments, in time order.
    public var transcript: [TranscriptSegment]

    /// Creates a lecture or discussion entry.
    public init(
        course: Course,
        kind: RecordingKind,
        number: Int?,
        section: String? = nil,
        topic: String?,
        date: Date,
        duration: TimeInterval,
        instructor: String? = nil,
        slidesPath: String? = nil,
        slideTextPath: String? = nil,
        transcript: [TranscriptSegment] = []
    ) {
        self.course = course
        self.kind = kind
        self.number = number
        self.section = section
        self.topic = topic
        self.date = date
        self.duration = duration
        self.instructor = instructor
        self.slidesPath = slidesPath
        self.slideTextPath = slideTextPath
        self.transcript = transcript
    }

    /// Repository path, such as `fall-2030/demo101/lectures/05-graph-walks.md`, or `lectures/midterm-review.md` for an extra.
    public var path: String {
        let prefix = number.map { LibraryFormat.pad($0) + "-" } ?? ""
        let file = "\(prefix)\(LibrarySlug.make(displayTopic)).md"
        let folder = LibraryPath.courseFolder(course)
        switch kind {
        case .lecture:
            return "\(folder)/lectures/\(file)"
        case .discussion:
            return "\(folder)/discussions/\(section ?? "unsorted")/\(file)"
        }
    }

    /// Heading, such as `DEMO 101 · Lecture 05 · Graph Walks`, or `DEMO 101 · Midterm Review` for an extra.
    public var title: String {
        guard let number else { return "\(course.code) · \(displayTopic)" }
        let label = kind == .lecture ? "Lecture" : "Discussion"
        return "\(course.code) · \(label) \(LibraryFormat.pad(number)) · \(displayTopic)"
    }

    /// File text: YAML front matter, the title, and the transcript as `[mm:ss]` lines.
    public var markdown: String {
        var frontMatter = [
            "course: \(LibraryFormat.yaml(course.code))",
            "term: \(LibraryFormat.yaml(course.term))",
            "kind: \(kind.rawValue)",
            number.map { "number: \($0)" },
            "topic: \(LibraryFormat.yaml(displayTopic))",
            "date: \(LibraryFormat.day(date))",
        ].compactMap { $0 }
        if let instructor {
            frontMatter.append("instructor: \(LibraryFormat.yaml(instructor))")
        }
        frontMatter.append("duration: \(LibraryFormat.yaml(LibraryFormat.clock(duration)))")
        if let slidesPath {
            frontMatter.append("slides: \(LibraryFormat.yaml(LibraryPath.relative(from: path, to: slidesPath)))")
        }
        if let slideTextPath {
            frontMatter.append("slide_text: \(LibraryFormat.yaml(LibraryPath.relative(from: path, to: slideTextPath)))")
        }
        frontMatter.append("transcript_source: \(LibraryFormat.yaml(transcriptSource))")

        var body = ["# \(title)", "", "## Transcript"]
        let lines = transcript.compactMap { segment -> String? in
            let text = LibraryFormat.inline(segment.text)
            return text.isEmpty ? nil : "[\(LibraryFormat.clock(segment.start))] \(text)"
        }
        if !lines.isEmpty {
            body += [""] + lines
        }
        return (["---"] + frontMatter + ["---", ""] + body).joined(separator: "\n") + "\n"
    }

    /// Topic as shown, with `Untitled` when there is none.
    var displayTopic: String {
        let text = LibraryFormat.inline(topic ?? "")
        return text.isEmpty ? "Untitled" : text
    }

    /// Where the text came from: Parakeet, Leccap with Lectern's fixes, or plain Leccap.
    private var transcriptSource: String {
        if transcript.contains(where: { $0.source == .parakeet }) { return "parakeet" }
        if transcript.contains(where: { !$0.changes.isEmpty }) { return "leccap + lectern fixes" }
        return "leccap"
    }
}
