import Foundation
import Testing
@testable import LecternTranscripts

@Suite("Cleanup of the T-07 fixture")
struct CleanupFixtureTests {
    /// Tests/Fixtures/leccap-context, found from this file so the tests run from any working directory.
    static let context = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // LecternTranscriptsTests
        .deletingLastPathComponent()  // Tests
        .appending(path: "Fixtures/leccap-context", directoryHint: .isDirectory)

    @Test func cleanedFixtureMatchesThePythonOutputExactly() throws {
        let context = try CleanupContext(
            folder: Self.context,
            lecture: 1,
            zipfFrequency: try WordFrequency.englishZipf()
        )
        let result = TranscriptCleanup.clean(
            segments(fromRows: try fixture("leccap-transcript.md")),
            context: context
        )
        #expect(result.markdown == (try fixture("leccap-transcript.cleaned.md")))
        #expect(result.changes == lines(try fixture("leccap-transcript.changes.txt")))
    }

    @Test func stutterAndNormalRepetitionSurvive() throws {
        let context = try CleanupContext(
            folder: Self.context,
            lecture: 1,
            zipfFrequency: try WordFrequency.englishZipf()
        )
        let result = TranscriptCleanup.clean(
            segments(fromRows: try fixture("leccap-transcript.md")),
            context: context
        )
        let texts = result.segments.map(\.text)
        #expect(texts.contains("I- I think the picture on the board will help here."))
        #expect(texts.contains("No, no, no, no, that's the wrong picture. Let's redraw it."))
        #expect(!result.changes.contains { $0.contains("I-") || $0.contains("No,") })
    }

    /// The lines of a fixture text file, without the trailing newline.
    private func lines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).map(String.init)
    }
}
