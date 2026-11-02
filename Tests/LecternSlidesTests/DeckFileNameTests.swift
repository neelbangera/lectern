import Testing
@testable import LecternSlides

@Suite("Deck file name mapping")
struct DeckFileNameTests {
    @Test(arguments: [
        DeckNameCase(fileName: "lec01-intro.pdf", stem: "01-intro", lectures: 1...1),
        DeckNameCase(fileName: "lec02-lec03_ER.pdf", title: "Entity Relationship", stem: "02-03-entity-relationship", lectures: 2...3),
        DeckNameCase(fileName: "lec04-reln.pdf", stem: "04-reln", lectures: 4...4, issue: .noTitle),
        DeckNameCase(fileName: "lec05-ER2reln.pdf", title: "ER to Relational", stem: "05-er-to-relational", lectures: 5...5),
        DeckNameCase(fileName: "lec06-RA.pdf", title: "Relational Algebra", stem: "06-relational-algebra", lectures: 6...6),
        DeckNameCase(fileName: "Lec 06 RA.pdf", title: "Relational Algebra", stem: "06-relational-algebra", lectures: 6...6),
        DeckNameCase(fileName: "LEC-06 RA.pdf", title: "Relational Algebra", stem: "06-relational-algebra", lectures: 6...6),
        DeckNameCase(fileName: "lec07-lec8-SQL.pdf", title: "SQL Basics", stem: "07-08-sql-basics", lectures: 7...8),
        DeckNameCase(fileName: "Lec 07 Lec 8 SQL.pdf", title: "SQL Basics", stem: "07-08-sql-basics", lectures: 7...8),
        DeckNameCase(fileName: "005-relational-algebra.pdf", title: "Relational Algebra", stem: "05-relational-algebra", discussion: 5, issue: .ambiguousNumber),
        DeckNameCase(fileName: "01-er-diagrams-p1-intro.pdf", stem: "01-er-diagrams-p1-intro", discussion: 1),
        DeckNameCase(fileName: "05.5-midterm-review.pdf", stem: "05.5-midterm-review", discussion: 5.5),
        DeckNameCase(fileName: "midterm-review.pdf", stem: "midterm-review", issue: .notMapped),
    ])
    func mapsFileNames(_ testCase: DeckNameCase) {
        let mapping = DeckFileName.map(testCase.fileName, title: testCase.title)

        #expect(mapping.stem == testCase.stem)
        #expect(mapping.lectures == testCase.lectures)
        #expect(mapping.discussion == testCase.discussion)
        #expect(mapping.issue == testCase.issue)
    }

    @Test func joinsLectureNumbersWithSpacesOrHyphens() {
        #expect(DeckFileName.normalized("Lec 06 RA.pdf") == "lec06 RA.pdf")
        #expect(DeckFileName.normalized("LEC-07 Lec 8 SQL.pdf") == "lec07 lec8 SQL.pdf")
        #expect(DeckFileName.normalized("lec06-RA.pdf") == "lec06-RA.pdf")
        #expect(DeckFileName.normalized("lectures-review.pdf") == "lectures-review.pdf")
    }

    @Test func classifiesFilesByMIMETypeOrName() {
        func file(_ name: String, _ mimeType: String) -> DriveFile {
            DriveFile(id: name, name: name, mimeType: mimeType, modifiedTime: .distantPast)
        }
        #expect(DeckFileKind(file("a.pdf", "application/pdf")) == .pdf)
        #expect(DeckFileKind(file("Lec 01", "application/vnd.google-apps.presentation")) == .pdf)
        #expect(DeckFileKind(file("a.pptx", "application/vnd.openxmlformats-officedocument.presentationml.presentation")) == .powerPoint)
        #expect(DeckFileKind(file("old.ppt", "application/octet-stream")) == .powerPoint)
        #expect(DeckFileKind(file("Notes.key", "application/x-iwork-keynote-sffkey")) == .unsupported)
        #expect(DeckFileKind(file("Unit 1", "application/vnd.google-apps.folder")) == .unsupported)
    }
}

/// One file name and the mapping it should produce.
struct DeckNameCase: Sendable, CustomTestStringConvertible {
    let fileName: String
    var title: String? = nil
    let stem: String
    var lectures: ClosedRange<Int>? = nil
    var discussion: Double? = nil
    var issue: DeckNameIssue? = nil

    var testDescription: String { fileName }
}
