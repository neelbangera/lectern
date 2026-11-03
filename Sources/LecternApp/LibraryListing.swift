import Foundation
import LecternCore

/// One row of the library list: a recording under its standard name, with its transcript state.
struct LibraryRow: Identifiable, Hashable {
    /// Leccap recording id.
    let id: Int
    /// `FAKE 101 · Lecture 01 · Topic`, or the owner's rename.
    let displayName: String
    /// The owner's rename, or nil when the standard name shows.
    let rename: String?
    /// Date and instructor or section, such as `Tue Sep 4 · Sample Instructor`.
    let subtitle: String
    let transcriptState: TranscriptState
    let isHidden: Bool
}

/// Turns one course's saved recordings into the library list, using the naming and section rules.
enum LibraryListing {
    /// The time zone for dates in names, the same default `SectionRules` uses.
    static let timeZone = TimeZone(identifier: "America/Detroit") ?? .current

    /// Rows for one course, newest first.
    ///
    /// Names come from every recording of the course, so numbers don't shift when a filter hides some. `showAllSections` ignores the course's discussion choice, and hidden recordings appear only with `showHidden`. `deckTopics` fills lecture topics that titles lack.
    static func rows(
        course: Course,
        recordings: [Recording],
        showAllSections: Bool,
        showHidden: Bool,
        deckTopics: [Int: String] = [:]
    ) -> [LibraryRow] {
        let raw = recordings.map { RawRecording(id: $0.id, title: $0.rawTitle, start: $0.start, fileUnder: $0.fileUnder) }
        let renames = recordings.reduce(into: [Int: String]()) { names, recording in
            if let name = recording.renameOverride {
                names[recording.id] = name
            }
        }
        let named = RecordingNaming.name(
            courseCode: course.code,
            term: course.term,
            recordings: raw,
            deckTopics: deckTopics,
            renames: renames,
            timeZone: timeZone
        )
        let choice: DiscussionChoice = showAllSections ? .all : course.discussionChoice
        let visible = Set(SectionRules.visibleRecordings(named, choice: choice).map(\.id))
        let namedByID = Dictionary(named.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        return recordings
            .filter { visible.contains($0.id) && (showHidden || !$0.isHidden) }
            .sorted { $0.start > $1.start }
            .map { recording in
                let name = namedByID[recording.id]
                return LibraryRow(
                    id: recording.id,
                    displayName: name?.displayName ?? recording.rawTitle,
                    rename: recording.renameOverride,
                    subtitle: name?.subtitle ?? "",
                    transcriptState: recording.transcriptState,
                    isHidden: recording.isHidden
                )
            }
    }
}
