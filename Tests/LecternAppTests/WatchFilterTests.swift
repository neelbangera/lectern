import Foundation
import LecternCore
import Testing
@testable import LecternApp
@testable import LecternPlayer

/// A fake discussion recording of section 011, a day after the matching fake lecture.
private func fakeDiscussionRecording(id: Int) -> Recording {
    var recording = fakeLectureRecording(id: id)
    recording.fileUnder = "Discussion - 011"
    recording.kind = .discussion
    return recording
}

@Suite("Watch history and library filters")
struct WatchFilterTests {
    @Test("Watch status follows the saved position, and a watched mark wins")
    func statusFromPosition() {
        let throwaway = ThrowawayDefaults()
        defer { throwaway.remove() }
        let history = WatchHistory(defaults: throwaway.defaults)
        #expect(history.status(recordingID: 1, duration: 1000) == .unwatched)

        history.save(position: 10, recordingID: 1, duration: 1000)
        #expect(history.status(recordingID: 1, duration: 1000) == .unwatched)

        history.save(position: 500, recordingID: 1, duration: 1000)
        #expect(history.status(recordingID: 1, duration: 1000) == .inProgress(0.5))

        history.save(position: 950, recordingID: 1, duration: 1000)
        #expect(history.status(recordingID: 1, duration: 1000) == .watched)
        // Finishing leaves a mark, so rewatching the start keeps it watched.
        history.save(position: 40, recordingID: 1, duration: 1000)
        #expect(history.status(recordingID: 1, duration: 1000) == .watched)

        history.setWatched(false, recordingID: 1)
        #expect(history.status(recordingID: 1, duration: 1000) == .unwatched)
        #expect(history.position(recordingID: 1) == nil)
    }

    @Test("The kind filter keeps only lectures or only discussions")
    func kindFilter() {
        let recordings = [fakeLectureRecording(id: 1), fakeDiscussionRecording(id: 2)]
        let lectures = LibraryListing.rows(course: fakeCourse(), recordings: recordings, showAllSections: true, showHidden: false, kind: .lecture)
        let discussions = LibraryListing.rows(course: fakeCourse(), recordings: recordings, showAllSections: true, showHidden: false, kind: .discussion)
        let both = LibraryListing.rows(course: fakeCourse(), recordings: recordings, showAllSections: true, showHidden: false)
        #expect(lectures.map(\.id) == [1])
        #expect(discussions.map(\.id) == [2])
        #expect(Set(both.map(\.id)) == [1, 2])
    }

    @Test("A recording counts as watched only within 5 minutes of the end")
    func watchedNearTheEnd() {
        let defaults = UserDefaults(suiteName: "WatchFilterTests.nearEnd")!
        defaults.removePersistentDomain(forName: "WatchFilterTests.nearEnd")
        let history = WatchHistory(defaults: defaults)
        let lecture = 80.0 * 60

        // 6 minutes left of an 80-minute lecture is past 90% but still in progress.
        history.save(position: lecture - 360, recordingID: 1, duration: lecture)
        #expect(history.status(recordingID: 1, duration: lecture) != .watched)
        history.save(position: lecture - 290, recordingID: 1, duration: lecture)
        #expect(history.status(recordingID: 1, duration: lecture) == .watched)

        // A 4-minute clip needs half of it played.
        history.save(position: 60, recordingID: 2, duration: 240)
        #expect(history.status(recordingID: 2, duration: 240) != .watched)
        history.save(position: 130, recordingID: 2, duration: 240)
        #expect(history.status(recordingID: 2, duration: 240) == .watched)
    }

    @Test("Unwatched only drops finished recordings and keeps started ones")
    func unwatchedFilter() {
        let recordings = [fakeLectureRecording(id: 1), fakeLectureRecording(id: 2), fakeLectureRecording(id: 3)]
        let status: [Int: WatchStatus] = [1: .watched, 2: .inProgress(0.4), 3: .unwatched]
        let rows = LibraryListing.rows(
            course: fakeCourse(), recordings: recordings, showAllSections: true, showHidden: false,
            unwatchedOnly: true, watch: { status[$0.id] ?? .unwatched }
        )
        #expect(Set(rows.map(\.id)) == [2, 3])
        #expect(rows.first { $0.id == 2 }?.watch == .inProgress(0.4))
    }
}
