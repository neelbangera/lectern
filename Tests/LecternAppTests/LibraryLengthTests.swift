import Foundation
import LecternCore
import LecternPlayer
import Testing
@testable import LecternApp

@Suite("Library lengths, time left, and sidebar counts")
struct LibraryLengthTests {
    private func row(id: Int, watch: WatchStatus, duration: TimeInterval = 4680) -> LibraryRow {
        LibraryRow(
            id: id,
            displayName: "FAKE 101 · Lecture \(id)",
            rename: nil,
            subtitle: "",
            transcriptState: .none,
            isHidden: false,
            watch: watch,
            duration: duration,
            start: .distantPast
        )
    }

    @Test func zeroAndUnknownDurationsHaveNoText() {
        #expect(LibraryListing.durationText(0) == nil)
        #expect(LibraryListing.durationText(-5) == nil)
        #expect(LibraryListing.durationText(.nan) == nil)
        #expect(LibraryListing.durationText(.infinity) == nil)
    }

    @Test func underOneMinuteSaysSo() {
        #expect(LibraryListing.durationText(0.5) == "under 1 min")
        #expect(LibraryListing.durationText(30) == "under 1 min")
        #expect(LibraryListing.durationText(59.9) == "under 1 min")
    }

    @Test func wholeMinutesAndHours() {
        #expect(LibraryListing.durationText(60) == "1 min")
        #expect(LibraryListing.durationText(2280) == "38 min")
        #expect(LibraryListing.durationText(3600) == "1 h")
        #expect(LibraryListing.durationText(4680) == "1 h 18 min")
        #expect(LibraryListing.durationText(7260) == "2 h 1 min")
    }

    @Test func timeLeftOnlyForStartedRecordings() {
        #expect(LibraryListing.timeLeftText(duration: 4680, status: .inProgress(0.5)) == "39 min left")
        #expect(LibraryListing.timeLeftText(duration: 4680, status: .inProgress(0)) == "1 h 18 min left")
        #expect(LibraryListing.timeLeftText(duration: 4680, status: .inProgress(0.99)) == "under 1 min left")
        #expect(LibraryListing.timeLeftText(duration: 4680, status: .unwatched) == nil)
        #expect(LibraryListing.timeLeftText(duration: 4680, status: .watched) == nil)
    }

    @Test func timeLeftIsNilWhenNothingIsLeftOrLengthIsUnknown() {
        #expect(LibraryListing.timeLeftText(duration: 4680, status: .inProgress(1)) == nil)
        #expect(LibraryListing.timeLeftText(duration: 0, status: .inProgress(0.5)) == nil)
    }

    @Test func timeLeftClampsTheFraction() {
        #expect(LibraryListing.timeLeftText(duration: 4680, status: .inProgress(-0.5)) == "1 h 18 min left")
        #expect(LibraryListing.timeLeftText(duration: 4680, status: .inProgress(1.5)) == nil)
    }

    @Test func lengthLabelJoinsLengthAndTimeLeft() {
        #expect(LibraryListing.lengthLabel(duration: 4680, status: .inProgress(0.5)) == "1 h 18 min · 39 min left")
        #expect(LibraryListing.lengthLabel(duration: 4680, status: .unwatched) == "1 h 18 min")
        #expect(LibraryListing.lengthLabel(duration: 30, status: .unwatched) == "under 1 min")
        #expect(LibraryListing.lengthLabel(duration: 0, status: .inProgress(0.5)) == nil)
    }

    @Test func unwatchedCountAtZeroAndNonZero() {
        #expect(LibraryListing.unwatchedCount(of: []) == 0)
        #expect(LibraryListing.unwatchedCount(of: [row(id: 1, watch: .watched), row(id: 2, watch: .watched)]) == 0)
        let mixed = [
            row(id: 1, watch: .unwatched),
            row(id: 2, watch: .inProgress(0.4)),
            row(id: 3, watch: .watched),
        ]
        #expect(LibraryListing.unwatchedCount(of: mixed) == 2)
    }
}
