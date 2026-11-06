import Foundation
import LecternCore
@testable import LecternPlayer
import Testing
@testable import LecternApp

@Suite("Time left at a saved speed")
struct LibraryTimeLeftSpeedTests {
    @Test func oneTimesSpeedKeepsThePlainTimeLeft() {
        #expect(LibraryListing.timeLeftText(duration: 4560, status: .inProgress(0.5), speed: 1) == "38 min left")
        #expect(LibraryListing.timeLeftText(duration: 4560, status: .inProgress(0.5), speed: nil) == "38 min left")
    }

    @Test func twoTimesSpeedAddsTheFasterTime() {
        #expect(LibraryListing.timeLeftText(duration: 4560, status: .inProgress(0.5), speed: 2) == "38 min left · 19 at 2×")
    }

    @Test func fractionalSpeedIsShownLikeThePlayer() {
        #expect(LibraryListing.timeLeftText(duration: 4560, status: .inProgress(0.5), speed: 1.75) == "38 min left · 22 at 1.75×")
    }

    @Test func fasterTimeRoundsToTheNearestWholeMinute() {
        // 2250 s left: 37 min at 1× (truncated), 18.75 min at 2× (rounded up to 19).
        #expect(LibraryListing.timeLeftText(duration: 4500, status: .inProgress(0.5), speed: 2) == "37 min left · 19 at 2×")
    }

    @Test func lessThanAMinuteAtSpeedReadsUnderOneMinute() {
        #expect(LibraryListing.timeLeftText(duration: 4560, status: .inProgress(0.99), speed: 2) == "under 1 min left · under 1 min at 2×")
    }

    @Test func noTimeLeftToShowAtSpeedWhenNotInProgress() {
        #expect(LibraryListing.timeLeftText(duration: 4560, status: .unwatched, speed: 2) == nil)
        #expect(LibraryListing.timeLeftText(duration: 4560, status: .watched, speed: 2) == nil)
    }

    @Test func lengthLabelIncludesTheFasterTime() {
        #expect(LibraryListing.lengthLabel(duration: 4560, status: .inProgress(0.5), speed: 2) == "1 h 16 min · 38 min left · 19 at 2×")
        #expect(LibraryListing.lengthLabel(duration: 4560, status: .inProgress(0.5), speed: 1) == "1 h 16 min · 38 min left")
    }

    @Test func rowsCarryTheCoursesSavedSpeed() {
        let throwaway = ThrowawayDefaults()
        defer { throwaway.remove() }
        PlayerMemory(defaults: throwaway.defaults, courseID: 1, recordingID: 1).save(speed: 2)

        let rows = LibraryListing.rows(
            course: fakeCourse(id: 1),
            recordings: [fakeLectureRecording(id: 1)],
            showAllSections: false,
            showHidden: false,
            watch: { _ in .inProgress(0.6) },
            defaults: throwaway.defaults
        )
        let row = rows.first
        #expect(row?.savedSpeed == 2)
        // 3000 s length; 40% left is 1200 s, or 10 min at 2×.
        #expect(row.flatMap { LibraryListing.lengthLabel(duration: $0.duration, status: $0.watch, speed: $0.savedSpeed) } == "50 min · 20 min left · 10 at 2×")
    }

    @Test func rowsWithoutASavedSpeedHaveNoFasterTime() {
        let throwaway = ThrowawayDefaults()
        defer { throwaway.remove() }

        let rows = LibraryListing.rows(
            course: fakeCourse(id: 1),
            recordings: [fakeLectureRecording(id: 1)],
            showAllSections: false,
            showHidden: false,
            watch: { _ in .inProgress(0.6) },
            defaults: throwaway.defaults
        )
        #expect(rows.first?.savedSpeed == nil)
    }
}
