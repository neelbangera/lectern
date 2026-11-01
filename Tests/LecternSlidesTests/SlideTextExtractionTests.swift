import Foundation
import Testing
@testable import LecternSlides

@Suite("Slide text extraction")
struct SlideTextExtractionTests {
    @Test func sectionsFollowPageOrder() {
        let text = SlideText(pageTexts: ["Alpha\nBeta", "Gamma"])
        #expect(text.markdown == "## Slide 1\n\nAlpha\nBeta\n\n## Slide 2\n\nGamma\n")
        #expect(text.title == "Alpha")
    }

    @Test func blankPagesStayAsEmptySections() {
        let text = SlideText(pageTexts: ["", " \n\t", "Text"])
        #expect(text.markdown == "## Slide 1\n\n## Slide 2\n\n## Slide 3\n\nText\n")
        #expect(text.title == nil)
    }

    @Test func trimsWhitespaceAndCollapsesBlankRuns() {
        let text = SlideText(pageTexts: ["  Title  \n\n\n   \n  Body line \n\n"])
        #expect(text.markdown == "## Slide 1\n\nTitle\n\nBody line\n")
        #expect(text.title == "Title")
    }

    @Test func titleComesOnlyFromTheFirstSlide() {
        #expect(SlideText(pageTexts: ["", "Second slide"]).title == nil)
        #expect(SlideText(pageTexts: ["\nIntro\nMore"]).title == "Intro")
    }

    @Test func emptyDeckHasNoMarkdown() {
        let text = SlideText(pageTexts: [])
        #expect(text.markdown == "")
        #expect(text.title == nil)
    }

    @Test func extractsEveryPageOfAPDF() throws {
        let text = try SlideTextExtractor.extract(from: fixture("deck-three-slides.pdf"))
        // PDFKit reports line breaks, not the gap that an empty fixture line leaves,
        // so "GROUP BY" and "COUNT and SUM" end up on adjacent lines.
        #expect(text.markdown == [
            "## Slide 1",
            "",
            "Relational Algebra",
            "Selection and projection",
            "Relations are sets of tuples",
            "",
            "## Slide 2",
            "",
            "Joins",
            "Natural join matches shared column names",
            "Theta join uses any predicate",
            "",
            "## Slide 3",
            "",
            "Aggregates",
            "GROUP BY",
            "COUNT and SUM",
            "",
        ].joined(separator: "\n"))
        #expect(text.title == "Relational Algebra")
    }

    @Test func keepsBlankPDFPagesAsEmptySections() throws {
        let text = try SlideTextExtractor.extract(from: fixture("deck-blank-slides.pdf"))
        #expect(text.markdown == [
            "## Slide 1",
            "",
            "## Slide 2",
            "",
            "SQL Basics",
            "SELECT and FROM",
            "",
            "## Slide 3",
            "",
        ].joined(separator: "\n"))
        #expect(text.title == nil)
    }

    @Test func lockedPDFThrows() {
        let url = fixture("deck-locked.pdf")
        #expect(throws: SlideTextError.locked(url)) {
            try SlideTextExtractor.extract(from: url)
        }
    }

    @Test func missingFileThrows() {
        let url = fixture("missing.pdf")
        #expect(throws: SlideTextError.unreadable(url)) {
            try SlideTextExtractor.extract(from: url)
        }
    }
}

/// A file in Tests/Fixtures/slides, found from this source file's location.
private func fixture(_ name: String) -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // LecternSlidesTests
        .deletingLastPathComponent()  // Tests
        .appending(path: "Fixtures/slides/\(name)")
}
