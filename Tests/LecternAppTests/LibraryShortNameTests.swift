import Foundation
import LecternCore
import Testing
@testable import LecternApp

@Suite("Library row names and transcript notes")
struct LibraryShortNameTests {
    private func row(_ name: String, rename: String? = nil) -> LibraryRow {
        LibraryRow(
            id: 1,
            courseCode: "FAKE 101",
            displayName: name,
            rename: rename,
            subtitle: "",
            transcriptState: .final,
            isHidden: false
        )
    }

    @Test func oneCourseDropsTheCourseCode() {
        #expect(LibraryListing.shortName(row("FAKE 101 · Lecture 05 · Joins"), showsCourse: false) == "Lecture 05 · Joins")
    }

    @Test func severalCoursesKeepTheCourseCode() {
        #expect(LibraryListing.shortName(row("FAKE 101 · Lecture 05 · Joins"), showsCourse: true) == "FAKE 101 · Lecture 05 · Joins")
    }

    @Test func untitledIsDropped() {
        #expect(LibraryListing.shortName(row("FAKE 101 · Lecture 17 · Untitled"), showsCourse: false) == "Lecture 17")
        #expect(LibraryListing.shortName(row("FAKE 101 · Lecture 17 · Untitled"), showsCourse: true) == "FAKE 101 · Lecture 17")
    }

    @Test func aRenameShowsAsWritten() {
        let renamed = row("FAKE 101 · Midterm · Untitled", rename: "FAKE 101 · Midterm · Untitled")
        #expect(LibraryListing.shortName(renamed, showsCourse: false) == "FAKE 101 · Midterm · Untitled")
    }

    @Test func onlyUnfinishedTranscriptsHaveANote() {
        #expect(LibraryListing.transcriptNote(.final) == nil)
        #expect(LibraryListing.transcriptNote(.temporary) == "Temporary transcript")
        #expect(LibraryListing.transcriptNote(.none) == "No transcript")
    }
}
