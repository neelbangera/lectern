import Testing
@testable import LecternCore

/// One deck file name, the title it was read with, and the reading it must give.
struct DeckNameExample: Sendable, CustomTestStringConvertible {
    let fileName: String
    var title: String? = nil
    let lectures: ClosedRange<Int>?
    var discussion: Double? = nil
    let stem: String

    var testDescription: String { fileName }
}

private let deckNameExamples: [DeckNameExample] = [
    // Lecture decks as the instructor names them. Without a title, abbreviations stay as written.
    DeckNameExample(fileName: "lec01-intro.pdf", lectures: 1...1, stem: "01-intro"),
    DeckNameExample(fileName: "lec02-lec03_ER.pdf", lectures: 2...3, stem: "02-03-er"),
    DeckNameExample(fileName: "lec04-reln.pdf", lectures: 4...4, stem: "04-reln"),
    DeckNameExample(fileName: "lec05-ER2reln.pdf", lectures: 5...5, stem: "05-er2reln"),
    DeckNameExample(fileName: "lec06-RA.pdf", lectures: 6...6, stem: "06-ra"),
    DeckNameExample(fileName: "lec07-lec8-SQL.pdf", lectures: 7...8, stem: "07-08-sql"),

    // Abbreviated topics take the slide title, slugified.
    DeckNameExample(
        fileName: "lec02-lec03_ER.pdf", title: "ER Model",
        lectures: 2...3, stem: "02-03-er-model"),
    DeckNameExample(
        fileName: "lec04-reln.pdf", title: "Relational Model",
        lectures: 4...4, stem: "04-relational-model"),
    DeckNameExample(
        fileName: "lec05-ER2reln.pdf", title: "ER to Relational",
        lectures: 5...5, stem: "05-er-to-relational"),
    DeckNameExample(
        fileName: "lec06-RA.pdf", title: "Relational Algebra",
        lectures: 6...6, stem: "06-relational-algebra"),
    DeckNameExample(
        fileName: "lec07-lec8-SQL.pdf", title: "SQL",
        lectures: 7...8, stem: "07-08-sql"),
    DeckNameExample(
        fileName: "lec02-lec03_ER.pdf", title: "E-R Model: Basics",
        lectures: 2...3, stem: "02-03-e-r-model-basics"),
    DeckNameExample(
        fileName: "lec02-lec03_ER.pdf", title: "—",
        lectures: 2...3, stem: "02-03-er"),
    DeckNameExample(fileName: "lec03.pdf", title: "Trees", lectures: 3...3, stem: "03-trees"),

    // A word of five or more letters is a real topic, so the slide title isn't used.
    DeckNameExample(
        fileName: "lec01-intro.pdf", title: "Introduction to Databases",
        lectures: 1...1, stem: "01-intro"),

    // Case, two-digit ranges, and a missing topic.
    DeckNameExample(fileName: "LEC01-INTRO.PDF", lectures: 1...1, stem: "01-intro"),
    DeckNameExample(
        fileName: "lec10-11-normalization.pdf",
        lectures: 10...11, stem: "10-11-normalization"),
    DeckNameExample(fileName: "lec03.pdf", lectures: 3...3, stem: "03"),

    // Discussion decks: a leading number, with a decimal for review sessions.
    DeckNameExample(
        fileName: "01-er-diagrams-p1-intro.pdf", lectures: nil, discussion: 1,
        stem: "01-er-diagrams-p1-intro"),
    DeckNameExample(
        fileName: "05.5-midterm-review.pdf", lectures: nil, discussion: 5.5,
        stem: "05.5-midterm-review"),
    DeckNameExample(
        fileName: "06-btrees-nosql-p3-intro.pdf", lectures: nil, discussion: 6,
        stem: "06-btrees-nosql-p3-intro"),

    // Other decks cover no lecture.
    DeckNameExample(fileName: "midterm-review.pdf", lectures: nil, stem: "midterm-review"),
    DeckNameExample(
        fileName: "MT.pdf", title: "Midterm Review",
        lectures: nil, stem: "midterm-review"),

    // Nothing usable in the name and no title.
    DeckNameExample(fileName: ".pdf", lectures: nil, stem: "untitled"),
]

@Test(arguments: deckNameExamples)
func readsInstructorDeckName(_ example: DeckNameExample) {
    let name = SlideDeckName(fileName: example.fileName, title: example.title)
    #expect(name.lectures == example.lectures)
    #expect(name.discussion == example.discussion)
    #expect(name.stem == example.stem)
}
