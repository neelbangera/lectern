import Foundation
import Testing
@testable import LecternTranscripts

/// One row's input and what fix_transcript.py's `correct` returns for it. The expected values are recorded from the Python.
struct GuardCase: Sendable, CustomTestStringConvertible {
    let name: String
    var lecture: [String] = []
    var glossary: [String] = []
    var names: [String] = []
    /// heard, right: each becomes a corrections.tsv row.
    var corrections: [[String]] = []
    let text: String
    let expected: String
    var changes: [String] = []

    var testDescription: String { name }
}

@Suite("Vocabulary check guards")
struct VocabularyCheckTests {
    static let cases: [GuardCase] = [
        GuardCase(
            name: "merges a nonword span into a lecture term",
            lecture: ["open addressing"],
            text: "use open adressing for this",
            expected: "use open addressing for this",
            changes: ["[00:00] open adressing -> open addressing"]
        ),
        GuardCase(
            name: "refuses to swap a real word for another real word",
            lecture: ["tree node"],
            text: "a tree lode here",
            expected: "a tree lode here"
        ),
        GuardCase(
            name: "leaves a span of everyday words alone",
            glossary: ["Lever"],
            text: "level lever",
            expected: "level lever"
        ),
        GuardCase(
            name: "does not join words across punctuation",
            glossary: ["MongoDB"],
            text: "Mango, DB",
            expected: "Mango, DB"
        ),
        GuardCase(
            name: "applies corrections.tsv as a whole-word match first",
            glossary: ["MongoDB"],
            corrections: [["Mango DB", "MongoDB"]],
            text: "Mango DB and mango",
            expected: "MongoDB and mango",
            changes: ["[00:00] corrections.tsv: \\bMango\\ DB\\b -> MongoDB"]
        ),
        GuardCase(
            name: "corrects a name split across two words",
            names: ["Dana Exampleson"],
            text: "Dana Examplesen said so",
            expected: "Dana Exampleson said so",
            changes: ["[00:00] Dana Examplesen -> Dana Exampleson"]
        ),
        GuardCase(
            name: "skips a word that only contains a term",
            glossary: ["Zanthrax"],
            text: "Zanthraxes are odd",
            expected: "Zanthraxes are odd"
        ),
        GuardCase(
            name: "corrects a single misheard word to a glossary term",
            glossary: ["Zanthrax"],
            text: "the zanthrux server",
            expected: "the Zanthrax server",
            changes: ["[00:00] zanthrux -> Zanthrax"]
        ),
        GuardCase(
            name: "leaves a term that is already written out",
            glossary: ["linearprobing"],
            text: "linear probing works",
            expected: "linear probing works"
        ),
        GuardCase(
            name: "leaves digits alone",
            glossary: ["MongoDB"],
            text: "in 2019 we used mongo db",
            expected: "in 2019 we used mongo db"
        ),
        GuardCase(
            name: "merges a capitalised misspelling into a single-word term",
            glossary: ["MongoDB"],
            text: "the MangoDB server",
            expected: "the MongoDB server",
            changes: ["[00:00] MangoDB -> MongoDB"]
        ),
        GuardCase(
            name: "accepts a nonword swapped for a real word",
            lecture: ["bucket chain"],
            text: "a bucket chian here",
            expected: "a bucket chain here",
            changes: ["[00:00] bucket chian -> bucket chain"]
        ),
        GuardCase(
            name: "leaves a span that starts on a function word",
            glossary: ["Quorblet"],
            text: "the Quorbit",
            expected: "the Quorbit"
        ),
        GuardCase(
            name: "leaves a span of common words alone when it's close to a term",
            lecture: ["bucket chain"],
            text: "a bucket chin here",
            expected: "a bucket chin here"
        ),
    ]

    @Test(arguments: cases)
    func correctMatchesFixTranscriptPy(_ guardCase: GuardCase) throws {
        let context = try Self.context(for: guardCase)
        let result = context.correct(guardCase.text, stamp: "00:00")
        #expect(result.text == guardCase.expected)
        #expect(result.changes == guardCase.changes)
    }

    /// A context folder built from the case's terms, written the way the context files are, then read by `CleanupContext`.
    static func context(for guardCase: GuardCase) throws -> CleanupContext {
        let folder = try VocabularyBuilderTests.temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        try (guardCase.glossary.joined(separator: "\n") + "\n")
            .write(to: folder.appending(path: "glossary.txt"), atomically: true, encoding: .utf8)
        try (guardCase.names.joined(separator: "\n") + "\n")
            .write(to: folder.appending(path: "names.txt"), atomically: true, encoding: .utf8)
        if !guardCase.lecture.isEmpty {
            let lectures = folder.appending(path: "lectures", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: lectures, withIntermediateDirectories: true)
            try (guardCase.lecture.joined(separator: "\n") + "\n")
                .write(to: lectures.appending(path: "001.txt"), atomically: true, encoding: .utf8)
        }
        if !guardCase.corrections.isEmpty {
            let rows = guardCase.corrections.map { $0.joined(separator: "\t") + "\n" }.joined()
            try ("# heard<TAB>right\n" + rows)
                .write(to: folder.appending(path: "corrections.tsv"), atomically: true, encoding: .utf8)
        }
        return try CleanupContext(
            folder: folder,
            lecture: 1,
            zipfFrequency: try WordFrequency.englishZipf()
        )
    }
}
