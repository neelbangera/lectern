/// Reads an instructor's slide deck file name into lecture numbers and a standard file stem.
///
/// `lec07-lec8-SQL.pdf` covers lectures 7–8 and gets the stem `07-08-sql`.
/// `01-er-diagrams-p1-intro.pdf` is discussion 1. `midterm-review.pdf` covers no lecture.
public struct SlideDeckName: Hashable, Sendable {
    /// Lecture numbers the deck covers, or nil when the name doesn't start with `lec`.
    public let lectures: ClosedRange<Int>?
    /// Discussion number such as `1` or `5.5`, or nil when the name doesn't start with a number.
    public let discussion: Double?
    /// Standard file name without extension, such as `07-08-sql`.
    public let stem: String

    /// Reads `fileName`. `title` is the deck's first slide text; it names the topic when the
    /// topic in the file name is an abbreviation such as `RA`.
    public init(fileName: String, title: String? = nil) {
        var words = Self.words(in: Self.removingExtension(from: fileName))
        var lectures: ClosedRange<Int>?
        var discussion: Double?
        var label = ""

        if let match = words.first?.lowercased().wholeMatch(of: /lec([0-9]+)/),
           let start = Int(match.1) {
            words.removeFirst()
            var end = start
            if let next = words.first?.lowercased().wholeMatch(of: /(?:lec)?([0-9]+)/),
               let number = Int(next.1), number >= start {
                words.removeFirst()
                end = number
            }
            lectures = start...end
            label = Self.twoDigits(start) + (end == start ? "" : "-" + Self.twoDigits(end))
        } else if let match = words.first?.wholeMatch(of: /([0-9]+)(?:\.([0-9]+))?/),
                  let integer = Int(match.1) {
            words.removeFirst()
            discussion = Double(match.0)
            label = Self.twoDigits(integer) + (match.2.map { "." + String($0) } ?? "")
        }

        let topic = words.joined(separator: " ")
        var topicSlug = Self.slug(topic)
        if Self.isAbbreviation(topic), let title, !Self.slug(title).isEmpty {
            topicSlug = Self.slug(title)
        }
        let parts = [label, topicSlug].filter { !$0.isEmpty }
        self.lectures = lectures
        self.discussion = discussion
        self.stem = parts.isEmpty ? "untitled" : parts.joined(separator: "-")
    }

    /// Splits on hyphens, underscores, and spaces.
    private static func words(in name: String) -> [String] {
        name.split(whereSeparator: { "-_ ".contains($0) }).map(String.init)
    }

    /// Drops a `.pdf` or presentation extension. Other dots, as in `05.5`, stay.
    private static func removingExtension(from fileName: String) -> String {
        guard let dot = fileName.lastIndex(of: "."),
              ["pdf", "pptx", "ppt", "key"]
                  .contains(fileName[fileName.index(after: dot)...].lowercased())
        else { return fileName }
        return String(fileName[..<dot])
    }

    /// True when no word in `topic` has five or more letters, such as `RA`, `SQL`, or `ER2reln`.
    private static func isAbbreviation(_ topic: String) -> Bool {
        topic.split(whereSeparator: { !$0.isLetter }).allSatisfy { $0.count < 5 }
    }

    /// Lowercase ASCII words joined by hyphens: `Relational Algebra` → `relational-algebra`.
    private static func slug(_ text: String) -> String {
        text.lowercased()
            .split(whereSeparator: { !($0.isASCII && ($0.isLetter || $0.isNumber)) })
            .joined(separator: "-")
    }

    /// Two-digit number for file names: `1` → `01`.
    private static func twoDigits(_ number: Int) -> String {
        number < 10 ? "0\(number)" : "\(number)"
    }
}
