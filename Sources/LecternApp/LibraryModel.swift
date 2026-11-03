import LecternCore
import Observation

/// The library window's state: the course it shows, its saved recordings, and the two list toggles.
@MainActor
@Observable
final class LibraryModel {
    /// Shows hidden recordings, dimmed, so they can be shown again.
    var showHidden = false
    /// Shows every discussion section, not only the one the owner attends.
    var showAllSections = false
    /// The course whose recordings are loaded.
    private(set) var courseID: Int?
    private(set) var recordings: [Recording] = []
    /// Lecture topics from the loaded course's slide decks.
    private(set) var deckTopics: [Int: String] = [:]
    private(set) var errorMessage: String?

    private let store: LibraryStore

    init(store: LibraryStore) {
        self.store = store
    }

    /// Loads the recordings of one course.
    func load(courseID: Int) async {
        self.courseID = courseID
        await reload()
    }

    /// The list for a course under the current toggles. Recordings of other courses are ignored.
    func rows(for course: Course) -> [LibraryRow] {
        LibraryListing.rows(
            course: course,
            recordings: recordings.filter { $0.courseID == course.id },
            showAllSections: showAllSections,
            showHidden: showHidden,
            deckTopics: course.id == courseID ? deckTopics : [:]
        )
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

    /// Reads the loaded course's recordings again, after background work changed them.
    func refresh() async {
        await reload()
    }

    /// Reads the loaded course's recordings again.
    private func reload() async {
        guard let courseID else { return }
        do {
            recordings = try await store.recordings(courseID: courseID)
            if let course = try await store.courses().first(where: { $0.id == courseID }) {
                deckTopics = try await store.deckTopics(course: course)
            }
            errorMessage = nil
        } catch {
            errorMessage = UserMessage.text(for: error)
        }
    }
}
