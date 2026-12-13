import Foundation
import Testing
@testable import LecternTranscripts

@Suite("Vocabulary builder")
struct VocabularyBuilderTests {
    /// Tests/Fixtures/vocabulary, found from this file so the tests run from any working directory.
    static let fixtures = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // LecternTranscriptsTests
        .deletingLastPathComponent()  // Tests
        .appending(path: "Fixtures/vocabulary", directoryHint: .isDirectory)

    @Test(arguments: ["test101", "test202"])
    func matchesContextPyOutputByteForByte(course: String) throws {
        let vocabulary = VocabularyBuilder(zipfFrequency: try Self.fixtureFrequency()).build(
            decks: try Self.decks(course: course),
            courseCode: VocabularyBuilder.courseCode(forSlug: course)
        )
        let output = try Self.temporaryFolder()
        defer { try? FileManager.default.removeItem(at: output) }
        try vocabulary.write(to: output)

        let expected = Self.fixtures.appending(path: "\(course)/context", directoryHint: .isDirectory)
        let expectedFiles = try Self.files(in: expected)
        #expect(try Self.files(in: output) == expectedFiles)
        for file in expectedFiles {
            let want = try Data(contentsOf: expected.appending(path: file))
            let got = try Data(contentsOf: output.appending(path: file))
            #expect(got == want, "\(course)/context/\(file)")
        }
    }

    @Test func leavesAnExistingCorrectionsFileAlone() throws {
        let output = try Self.temporaryFolder()
        defer { try? FileManager.default.removeItem(at: output) }
        let corrections = output.appending(path: "corrections.tsv")
        let owned = "heard\tcorrect\nsequl\tSQL\n"
        try owned.write(to: corrections, atomically: true, encoding: .utf8)

        try VocabularyBuilder(zipfFrequency: { _ in 0 })
            .build(decks: [], courseCode: "TEST 101")
            .write(to: output)

        #expect(try String(contentsOf: corrections, encoding: .utf8) == owned)
    }

    @Test func courseCodeComesFromTheFolderSlug() {
        #expect(VocabularyBuilder.courseCode(forSlug: "demo301") == "DEMO 301")
        #expect(VocabularyBuilder.courseCode(forSlug: "test101") == "TEST 101")
    }

    @Test func deckNamesGiveTheirLectureNumbers() {
        #expect(VocabularyBuilder.lectureNumbers(in: "001-relations.pdf") == [1])
        #expect(VocabularyBuilder.lectureNumbers(in: "002-003-sql.pdf") == [2, 3])
        #expect(VocabularyBuilder.lectureNumbers(in: "syllabus.pdf").isEmpty)
    }

    /// Slide decks as Markdown, read in file name order, the order context.py's sorted() gives.
    static func decks(course: String) throws -> [SlideDeck] {
        let slides = fixtures.appending(path: "\(course)/slides", directoryHint: .isDirectory)
        let files = try FileManager.default.contentsOfDirectory(at: slides, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "md" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        return try files.map { file in
            SlideDeck(name: file.lastPathComponent, markdown: try String(contentsOf: file, encoding: .utf8))
        }
    }

    /// wordfreq's values for the fixture words, exported by export_python.py. A word the table lacks is a test failure.
    static func fixtureFrequency() throws -> (String) -> Double {
        var table: [String: Double] = [:]
        let lines = try String(contentsOf: fixtures.appending(path: "zipf-en.tsv"), encoding: .utf8)
        for line in lines.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
            let columns = line.split(separator: "\t")
            table[String(columns[0])] = Double(columns[1])
        }
        return { word in
            guard let value = table[word] else {
                Issue.record("zipf-en.tsv has no value for \"\(word)\"")
                return 0
            }
            return value
        }
    }

    /// Relative paths of the regular files under `folder`, sorted.
    static func files(in folder: URL) throws -> [String] {
        let fileManager = FileManager.default
        return try fileManager.subpathsOfDirectory(atPath: folder.path)
            .filter { path in
                var isDirectory: ObjCBool = false
                fileManager.fileExists(atPath: folder.appending(path: path).path, isDirectory: &isDirectory)
                return !isDirectory.boolValue
            }
            .sorted()
    }

    /// A new, empty folder under the system temporary directory.
    static func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
