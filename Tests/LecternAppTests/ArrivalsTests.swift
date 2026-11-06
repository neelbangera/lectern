import Foundation
import LecternCore
import Testing
@testable import LecternApp

@Suite("Library arrivals and notices")
struct ArrivalsTests {
    /// A fake library row. Only its id, transcript state, and hidden flag matter to arrivals.
    private func row(_ id: Int, state: TranscriptState = .none, hidden: Bool = false) -> LibraryRow {
        LibraryRow(
            id: id,
            courseID: 1,
            courseCode: "FAKE 101",
            displayName: "FAKE 101 · Lecture \(id) · Topic",
            rename: nil,
            subtitle: "",
            transcriptState: state,
            isHidden: hidden
        )
    }

    @Test("The first snapshot after launch notifies nothing")
    func firstSnapshot() {
        let arrivals = AppNotifications.arrivals(before: nil, after: [row(1), row(2, state: .final)])
        #expect(arrivals.isEmpty)
    }

    @Test("A recording missing from the earlier snapshot is new")
    func newRecording() {
        let arrivals = AppNotifications.arrivals(before: [row(1)], after: [row(1), row(2)])
        #expect(arrivals == [Arrival(kind: .new, row: row(2))])
    }

    @Test("A transcript that became final is reported")
    func becameFinal() {
        let arrivals = AppNotifications.arrivals(
            before: [row(1, state: .temporary)],
            after: [row(1, state: .final)]
        )
        #expect(arrivals == [Arrival(kind: .finalTranscript, row: row(1, state: .final))])
    }

    @Test("Unchanged rows notify nothing")
    func unchanged() {
        let before = [row(1), row(2, state: .temporary), row(3, state: .final)]
        #expect(AppNotifications.arrivals(before: before, after: before).isEmpty)
    }

    @Test("Hidden recordings don't arrive, and unhiding a known one is not new")
    func hiddenRows() {
        #expect(AppNotifications.arrivals(before: [row(1)], after: [row(1), row(2, hidden: true)]).isEmpty)
        #expect(AppNotifications.arrivals(before: [row(1, hidden: true)], after: [row(1)]).isEmpty)
    }

    @Test("Notifications are on until the owner turns them off")
    func enabledByDefault() {
        let saved = ThrowawayDefaults()
        defer { saved.remove() }
        #expect(AppNotifications.isEnabled(saved.defaults))
        saved.defaults.set(false, forKey: AppNotifications.enabledKey)
        #expect(!AppNotifications.isEnabled(saved.defaults))
    }

    @Test("Titles name the course and lecture, with the final transcript prefix")
    func titles() {
        #expect(AppNotifications.title(for: Arrival(kind: .new, row: row(6))) == "New: FAKE 101 · Lecture 6")
        #expect(
            AppNotifications.title(for: Arrival(kind: .finalTranscript, row: row(6)))
                == "Final transcript: FAKE 101 · Lecture 6"
        )
    }
}
