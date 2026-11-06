import Foundation
import LecternCore
import LecternPlayer
import Observation

/// The library window's state: the courses it shows, their saved recordings, and the list filters.
@MainActor
@Observable
final class LibraryModel {
    /// Shows hidden recordings, dimmed, so they can be shown again.
    var showHidden = false
    /// Shows every discussion section, not only the one the owner attends.
    var showAllSections = false
    /// Shows only lectures or only discussions; nil shows both.
    var kindFilter: RecordingKind?
    /// Leaves out recordings the owner has finished.
    var unwatchedOnly = false
    /// The courses whose recordings are loaded.
    private(set) var courseIDs: [Int] = []
    private(set) var recordings: [Recording] = []
    /// Lecture topics from each loaded course's slide decks, by course id.
    private(set) var deckTopics: [Int: [Int: String]] = [:]
    private(set) var errorMessage: String?

    private let store: LibraryStore
    private let watchHistory: WatchHistory
    /// Bumped when watch positions may have changed, so rows read them again.
    private var watchRevision = 0

    init(store: LibraryStore, defaults: UserDefaults = .standard) {
        self.store = store
        watchHistory = WatchHistory(defaults: defaults)
    }

    /// Loads the recordings of one course.
    func load(courseID: Int) async {
        await load(courseIDs: [courseID])
    }

    /// Loads the recordings of several courses, for the All Courses view.
    func load(courseIDs: [Int]) async {
        self.courseIDs = courseIDs
        await reload()
    }

    /// The list for a course under the current toggles. Recordings of other courses are ignored.
    func rows(for course: Course) -> [LibraryRow] {
        rows(for: course, kind: kindFilter, unwatchedOnly: unwatchedOnly)
    }

    /// The lists of several courses merged, newest first. Each course is named on its own, so numbers stay per course.
    func rows(for courses: [Course]) -> [LibraryRow] {
        rows(for: courses, kind: kindFilter, unwatchedOnly: unwatchedOnly)
    }

    /// How many lectures and discussions the owner hasn't finished, among those the section and hidden toggles show.
    func unwatchedCounts(for courses: [Course]) -> (lectures: Int, discussions: Int) {
        let unwatched = rows(for: courses, kind: nil, unwatchedOnly: true)
        let lectures = unwatched.count { $0.kind == .lecture }
        return (lectures, unwatched.count - lectures)
    }

    /// How many recordings of one course the owner hasn't finished, for its sidebar badge. Hidden recordings and discussion sections the course doesn't attend are left out, whatever the list toggles say.
    func sidebarUnwatchedCount(for course: Course) -> Int {
        _ = watchRevision
        let rows = LibraryListing.rows(
            course: course,
            recordings: recordings.filter { $0.courseID == course.id },
            showAllSections: false,
            showHidden: false,
            deckTopics: deckTopics[course.id] ?? [:],
            watch: watchStatus
        )
        return LibraryListing.unwatchedCount(of: rows)
    }

    /// Marks recordings watched, or unwatched from the start.
    func setWatched(_ watched: Bool, recordingIDs: some Sequence<Int>) {
        for id in recordingIDs {
            watchHistory.setWatched(watched, recordingID: id)
        }
        watchRevision += 1
    }

    /// Reads watch positions again, after the player saved one.
    func watchPositionsChanged() {
        watchRevision += 1
    }

    private func rows(for courses: [Course], kind: RecordingKind?, unwatchedOnly: Bool) -> [LibraryRow] {
        courses
            .flatMap { rows(for: $0, kind: kind, unwatchedOnly: unwatchedOnly) }
            .sorted { $0.start > $1.start }
    }

    private func rows(for course: Course, kind: RecordingKind?, unwatchedOnly: Bool) -> [LibraryRow] {
        _ = watchRevision
        return LibraryListing.rows(
            course: course,
            recordings: recordings.filter { $0.courseID == course.id },
            showAllSections: showAllSections,
            showHidden: showHidden,
            deckTopics: deckTopics[course.id] ?? [:],
            kind: kind,
            unwatchedOnly: unwatchedOnly,
            watch: watchStatus
        )
    }

    private func watchStatus(_ recording: Recording) -> WatchStatus {
        watchHistory.status(recordingID: recording.id, duration: recording.duration)
    }

    /// Hides or shows one recording of the loaded course.
    func setHidden(_ hidden: Bool, recordingID: Int) async {
        do {
            try await store.setHidden(hidden, recordingID: recordingID)
        } catch {
            errorMessage = UserMessage.text(for: error)
            return
        }
        await reload()
    }

    /// Saves the owner's name for one recording of the loaded course. Blank text clears the rename, so the standard name shows again.
    func rename(recordingID: Int, to text: String) async {
        do {
            try await store.setRenameOverride(Self.renameOverride(from: text), recordingID: recordingID)
        } catch {
            errorMessage = UserMessage.text(for: error)
            return
        }
        await reload()
    }

    /// The rename that typed text stands for: the trimmed text, or nil when nothing is left.
    static func renameOverride(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Reads the loaded courses' recordings again, after background work changed them.
    func refresh() async {
        await reload()
    }

    /// Reads the loaded courses' recordings again.
    private func reload() async {
        guard !courseIDs.isEmpty else { return }
        do {
            recordings = try await store.recordings(courseIDs: courseIDs)
            var topics: [Int: [Int: String]] = [:]
            for course in try await store.courses() where courseIDs.contains(course.id) {
                topics[course.id] = try await store.deckTopics(course: course)
            }
            deckTopics = topics
            errorMessage = nil
        } catch {
            errorMessage = UserMessage.text(for: error)
        }
    }
}
