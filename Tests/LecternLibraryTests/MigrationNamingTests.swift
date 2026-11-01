import Testing
@testable import LecternLibrary

@Test func lectureDeckNamesGiveTheLectureNumbersAndStem() {
    let single = LegacySlideName(fileName: "005-graph-walks.pdf", isDiscussion: false)
    #expect(single.lectures == 5...5)
    #expect(single.label == "05")
    #expect(single.stem == "05-graph-walks")
    #expect(single.topic == "Graph walks")

    let range = LegacySlideName(fileName: "007-008-sorting.pdf", isDiscussion: false)
    #expect(range.lectures == 7...8)
    #expect(range.stem == "07-08-sorting")
    #expect(range.topic == "Sorting")

    let unnumbered = LegacySlideName(fileName: "midterm-review.pdf", isDiscussion: false)
    #expect(unnumbered.lectures == nil)
    #expect(unnumbered.stem == "midterm-review")
    #expect(unnumbered.topic == nil)
}

@Test func discussionDeckNamesKeepDecimalNumbers() {
    let half = LegacySlideName(fileName: "05.5-midterm-review.pdf", isDiscussion: true)
    #expect(half.discussion == 5.5)
    #expect(half.label == "05.5")
    #expect(half.stem == "05.5-midterm-review")

    let whole = LegacySlideName(fileName: "01-intro-lab.pdf", isDiscussion: true)
    #expect(whole.discussion == 1)
    #expect(whole.stem == "01-intro-lab")
    #expect(whole.topic == "Intro lab")
}

@Test func foldersClassifyEveryKindOfOldFile() {
    #expect(LegacyRole(relative: "001.md") == .lecture(1, timed: false))
    #expect(LegacyRole(relative: "timestamped/001.md") == .lecture(1, timed: true))
    #expect(LegacyRole(relative: "discussions/002.md") == .discussion(2, timed: false))
    #expect(LegacyRole(relative: "discussions/timestamped/002.md") == .discussion(2, timed: true))
    #expect(LegacyRole(relative: "slides/005-graph-walks.pdf") == .lectureSlides("005-graph-walks.pdf"))
    #expect(LegacyRole(relative: "slides/discussions/01-intro-lab.pdf") == .discussionSlides("01-intro-lab.pdf"))
    #expect(LegacyRole(relative: "readings/background/00-primer.pdf") == .reading("background/00-primer.pdf"))
    #expect(LegacyRole(relative: "notes/010.md") == .note("010.md"))
    #expect(LegacyRole(relative: "misc.txt") == .unknown)
}
