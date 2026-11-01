import Foundation
import Testing
@testable import LecternTranscripts

@Suite("Bundled word frequencies")
struct WordFrequencyTests {
    @Test func zipfMatchesWordfreqOnTheParityTable() throws {
        let zipf = try WordFrequency.englishZipf()
        var mismatches: [String] = []
        for row in try cleanupFixtureRows("zipf-parity.tsv") {
            let query = row[0]
            let python = try #require(Double(row[1]))
            let got = zipf(query)
            // At 2.0 or more the value must be exact. Below 2.0 it may be 0 or the real value, as long as it stays
            // below 2.0, because every caller compares against 2.0 or higher and gets the same answer.
            let agrees = python >= 2.0 ? got == python : got < 2.0
            if !agrees {
                mismatches.append("\"\(query)\": Swift \(got), wordfreq \(python)")
            }
        }
        #expect(mismatches.isEmpty, "\(mismatches)")
    }

    @Test func readsKnownWordsAndZeroForTheRest() throws {
        let zipf = try WordFrequency.englishZipf()
        #expect(zipf("the") == 7.73)
        #expect(zipf("I-") == 7.09)
        #expect(zipf("thrux") == 0)
        #expect(zipf("") == 0)
    }

    @Test(arguments: ["test101", "test202"])
    func vocabularyBuilderMatchesContextPyWithTheBundledList(course: String) throws {
        let vocabulary = VocabularyBuilder(zipfFrequency: try WordFrequency.englishZipf()).build(
            decks: try VocabularyBuilderTests.decks(course: course),
            courseCode: VocabularyBuilder.courseCode(forSlug: course)
        )
        let output = try VocabularyBuilderTests.temporaryFolder()
        defer { try? FileManager.default.removeItem(at: output) }
        try vocabulary.write(to: output)

        let expected = VocabularyBuilderTests.fixtures.appending(path: "\(course)/context", directoryHint: .isDirectory)
        let expectedFiles = try VocabularyBuilderTests.files(in: expected)
        #expect(try VocabularyBuilderTests.files(in: output) == expectedFiles)
        for file in expectedFiles {
            let want = try Data(contentsOf: expected.appending(path: file))
            let got = try Data(contentsOf: output.appending(path: file))
            #expect(got == want, "\(course)/context/\(file)")
        }
    }
}

/// A table in Tests/Fixtures/cleanup, split into tab-separated columns. "#" comment lines are skipped.
func cleanupFixtureRows(_ name: String) throws -> [[String]] {
    let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // LecternTranscriptsTests
        .deletingLastPathComponent()  // Tests
        .appending(path: "Fixtures/cleanup", directoryHint: .isDirectory)
    return try String(contentsOf: folder.appending(path: name), encoding: .utf8)
        .split(whereSeparator: \.isNewline)
        .filter { !$0.hasPrefix("#") }
        .map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
}
