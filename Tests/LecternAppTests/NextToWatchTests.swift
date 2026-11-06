import Foundation
import LecternCore
import LecternPlayer
import Testing
@testable import LecternApp

@Suite("Next to watch")
struct NextToWatchTests {
    /// A fake recording that started `day` days after the epoch, so dates and ids can disagree.
    private func item(_ id: Int, day: Int, hidden: Bool = false, junk: Bool = false) -> Recording {
        var recording = fakeLectureRecording(id: id)
        recording.start = Date(timeIntervalSince1970: 1_000_000_000 + Double(day) * 86_400)
        recording.isHidden = hidden
        recording.isJunk = junk
        return recording
    }

    /// Each listed id's watch status; any other id is unwatched.
    private func status(_ statuses: [Int: WatchStatus]) -> (Recording) -> WatchStatus {
        { statuses[$0.id] ?? .unwatched }
    }

    @Test func inProgressBeatsAnEarlierUnwatched() {
        let recordings = [item(1, day: 1), item(2, day: 2)]
        let next = LibraryListing.nextToWatch(in: recordings, status: status([2: .inProgress(0.4)]))
        #expect(next?.id == 2)
    }

    @Test func oldestInProgressWins() {
        let recordings = [item(1, day: 1), item(2, day: 2), item(3, day: 3)]
        let next = LibraryListing.nextToWatch(in: recordings, status: status([2: .inProgress(0.2), 3: .inProgress(0.9)]))
        #expect(next?.id == 2)
    }

    @Test func oldestUnwatchedWhenNothingIsStarted() {
        // Passed newest first, so the oldest has to be found by date rather than by list position.
        let recordings = [item(3, day: 3), item(1, day: 1), item(2, day: 2)]
        let next = LibraryListing.nextToWatch(in: recordings, status: status([:]))
        #expect(next?.id == 1)
    }

    @Test func watchedRecordingsAreSkipped() {
        let recordings = [item(1, day: 1), item(2, day: 2), item(3, day: 3)]
        let next = LibraryListing.nextToWatch(in: recordings, status: status([1: .watched, 2: .watched]))
        #expect(next?.id == 3)
    }

    @Test func noneLeftIsNil() {
        let recordings = [item(1, day: 1), item(2, day: 2)]
        #expect(LibraryListing.nextToWatch(in: recordings, status: status([1: .watched, 2: .watched])) == nil)
        #expect(LibraryListing.nextToWatch(in: [], status: status([:])) == nil)
    }

    @Test func hiddenAndJunkAreLeftOut() {
        let recordings = [item(1, day: 1, hidden: true), item(2, day: 2, junk: true), item(3, day: 3)]
        #expect(LibraryListing.nextToWatch(in: recordings, status: status([:]))?.id == 3)
    }

    @Test func hiddenInProgressIsLeftOut() {
        let recordings = [item(1, day: 1, hidden: true), item(2, day: 2)]
        let next = LibraryListing.nextToWatch(in: recordings, status: status([1: .inProgress(0.5)]))
        #expect(next?.id == 2)
    }

    @Test func sameDateGoesByID() {
        let recordings = [item(5, day: 1), item(4, day: 1)]
        #expect(LibraryListing.nextToWatch(in: recordings, status: status([:]))?.id == 4)
    }
}
