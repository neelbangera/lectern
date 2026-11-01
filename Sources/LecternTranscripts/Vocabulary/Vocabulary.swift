import Foundation

/// One deck of slide Markdown. Only the lecture prefix of `name` matters: "002-003-" covers lectures 2 and 3.
public struct SlideDeck: Equatable, Sendable {
    /// The deck's file name, such as "002-003-sql.pdf".
    public let name: String
    /// The deck's Markdown, one "## Slide N" section per page.
    public let markdown: String

    /// Pairs a deck's file name with its Markdown.
    public init(name: String, markdown: String) {
        self.name = name
        self.markdown = markdown
    }
}

/// A course's ranked vocabulary, as `VocabularyBuilder` produces it.
public struct Vocabulary: Equatable, Sendable {
    /// Course-wide terms, most widely spread across decks first.
    public let glossary: [String]
    /// Ranked terms for each lecture number.
    public let lectures: [Int: [String]]
    /// Capitalized names from the slides that no lowercase word in the prose matches.
    public let names: [String]

    /// Writes glossary.txt, lectures/NNN.txt, and names.txt into `directory`, and corrections.tsv only when it is missing.
    public func write(to directory: URL) throws {
        let fileManager = FileManager.default
        let lectureFolder = directory.appending(path: "lectures", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: lectureFolder, withIntermediateDirectories: true)
        try Self.text(glossary).write(to: directory.appending(path: "glossary.txt"), atomically: true, encoding: .utf8)
        for (lecture, terms) in lectures {
            let file = lectureFolder.appending(path: Self.fileName(for: lecture))
            try Self.text(terms).write(to: file, atomically: true, encoding: .utf8)
        }
        try Self.text(names).write(to: directory.appending(path: "names.txt"), atomically: true, encoding: .utf8)

        let corrections = directory.appending(path: "corrections.tsv")
        if !fileManager.fileExists(atPath: corrections.path) {
            try "# heard\tcorrect\n".write(to: corrections, atomically: true, encoding: .utf8)
        }
    }

    /// One item per line with a final newline, so an empty list is a lone newline, as context.py writes it.
    private static func text(_ items: [String]) -> String {
        items.joined(separator: "\n") + "\n"
    }

    /// "7" becomes "007.txt", matching context.py's `{n:03d}`.
    private static func fileName(for lecture: Int) -> String {
        let digits = String(lecture)
        return String(repeating: "0", count: max(0, 3 - digits.count)) + digits + ".txt"
    }
}
