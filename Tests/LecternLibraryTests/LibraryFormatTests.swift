import Testing
@testable import LecternLibrary

@Test func clocksUseMinutesAndSecondsUnderAnHour() {
    #expect(LibraryFormat.clock(0) == "00:00")
    #expect(LibraryFormat.clock(59.9) == "00:59")
    #expect(LibraryFormat.clock(600) == "10:00")
    #expect(LibraryFormat.clock(3600) == "1:00:00")
    #expect(LibraryFormat.clock(-3) == "00:00")
}

@Test func daysUseTheCourseTimeZone() {
    // 23:30 on Sept 15 in Detroit is already Sept 16 in UTC.
    #expect(LibraryFormat.day(detroit(2030, 9, 15, hour: 23, minute: 30)) == "2030-09-15")
    #expect(LibraryFormat.day(detroit(2031, 1, 2, hour: 0)) == "2031-01-02")
}

@Test func yamlValuesQuoteOnlyWhenNeeded() {
    #expect(LibraryFormat.yaml("Relational Algebra") == "Relational Algebra")
    #expect(LibraryFormat.yaml("../slides/05-deck.pdf") == "../slides/05-deck.pdf")
    #expect(LibraryFormat.yaml("Yes") == "\"Yes\"")
    #expect(LibraryFormat.yaml("2030") == "\"2030\"")
    #expect(LibraryFormat.yaml("Joins: inner  and outer") == "\"Joins: inner and outer\"")
    #expect(LibraryFormat.yaml("Say \"hi\"") == "\"Say \\\"hi\\\"\"")
    #expect(LibraryFormat.yaml("Café") == "\"Café\"")
}

@Test func tableCellsStayOnOneLineWithEscapedPipes() {
    #expect(LibraryFormat.cell("Proofs | Induction\nnotes") == "Proofs \\| Induction notes")
}
