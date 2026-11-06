import Foundation
import LecternCore
import LecternPlayer

/// One row of the library list: a recording under its standard name, with its transcript state.
struct LibraryRow: Identifiable, Hashable {
    /// Leccap recording id.
    let id: Int
    /// The course it belongs to, and that course's code, such as `FAKE 101`.
    var courseID = 0
    var courseCode = ""
    /// `FAKE 101 · Lecture 01 · Topic`, or the owner's rename.
    let displayName: String
    /// The owner's rename, or nil when the standard name shows.
    let rename: String?
    /// Date and instructor or section, such as `Tue Sep 4 · Sample Instructor`.
    let subtitle: String
    let transcriptState: TranscriptState
    let isHidden: Bool
    /// Lecture or discussion.
    var kind: RecordingKind = .lecture
    /// How far the owner has watched it.
    var watch: WatchStatus = .unwatched
    /// Length in seconds; zero when unknown.
    var duration: TimeInterval = 0
    /// When it was recorded.
    var start: Date = .distantPast
    /// The course's saved playback speed, or nil. The time left shows it when it isn't 1×.
    var savedSpeed: Float? = nil

    /// Whether the owner hasn't finished it yet. A started recording counts.
    var isUnwatched: Bool { watch != .watched }
}

/// Turns one course's saved recordings into the library list, using the naming and section rules.
enum LibraryListing {
    /// The time zone for dates in names, the same default `SectionRules` uses.
    static let timeZone = TimeZone(identifier: "America/Detroit") ?? .current

    /// Rows for one course, newest first.
    ///
    /// Names come from every recording of the course, so numbers don't shift when a filter hides some. `showAllSections` ignores the course's discussion choice, and hidden recordings appear only with `showHidden`. `deckTopics` fills lecture topics that titles lack. `kind` keeps only lectures or only discussions, `unwatchedOnly` drops finished ones, and `watch` says how far each one has been watched. `defaults` holds the course's saved playback speed, which each row carries.
    static func rows(
        course: Course,
        recordings: [Recording],
        showAllSections: Bool,
        showHidden: Bool,
        deckTopics: [Int: String] = [:],
        kind: RecordingKind? = nil,
        unwatchedOnly: Bool = false,
        watch: (Recording) -> WatchStatus = { _ in .unwatched },
        defaults: UserDefaults = .standard
    ) -> [LibraryRow] {
        let speed = PlayerMemory.savedSpeed(courseID: course.id, defaults: defaults)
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
                    courseID: course.id,
                    courseCode: course.code,
                    displayName: name?.displayName ?? recording.rawTitle,
                    rename: recording.renameOverride,
                    subtitle: name?.subtitle ?? "",
                    transcriptState: recording.transcriptState,
                    isHidden: recording.isHidden,
                    kind: name?.kind ?? recording.kind,
                    watch: watch(recording),
                    duration: recording.duration,
                    start: recording.start,
                    savedSpeed: speed
                )
            }
            .filter { row in
                (kind == nil || row.kind == kind) && (!unwatchedOnly || row.isUnwatched)
            }
    }

    /// A length such as `1 h 18 min`, `2 h`, `38 min`, or `under 1 min`. Nil when the length is zero or unknown.
    static func durationText(_ seconds: TimeInterval) -> String? {
        guard seconds.isFinite, seconds > 0 else { return nil }
        guard seconds >= 60 else { return "under 1 min" }
        let minutes = Int(seconds / 60)
        let hours = minutes / 60
        if hours == 0 { return "\(minutes) min" }
        let rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }

    /// The time left for a started recording, such as `38 min left`. At a saved speed other than 1×, it adds the time left at that speed, such as `38 min left · 19 at 2×`. Nil unless it's in progress with time left.
    static func timeLeftText(duration: TimeInterval, status: WatchStatus, speed: Float? = nil) -> String? {
        guard case .inProgress(let fraction) = status, fraction.isFinite, duration > 0 else { return nil }
        let remaining = duration * (1 - min(max(fraction, 0), 1))
        guard let left = durationText(remaining).map({ "\($0) left" }) else { return nil }
        guard let speed, speed.isFinite, speed > 0, speed != 1 else { return left }
        let minutes = (remaining / TimeInterval(speed) / 60).rounded()
        let faster = minutes < 1 ? "under 1 min" : "\(Int(minutes))"
        return "\(left) · \(faster) at \(speedLabel(speed))"
    }

    /// The length, then the time left for a started recording, joined with a dot. Nil when the length is unknown.
    static func lengthLabel(duration: TimeInterval, status: WatchStatus, speed: Float? = nil) -> String? {
        guard let length = durationText(duration) else { return nil }
        return [length, timeLeftText(duration: duration, status: status, speed: speed)].compactMap(\.self).joined(separator: " · ")
    }

    /// A playback speed the way the player shows it, such as `2×` or `1.75×`. Same format as `PlayerModel.speedText`, which is internal to LecternPlayer.
    private static func speedLabel(_ speed: Float) -> String {
        speed.formatted(.number.precision(.fractionLength(0...2))) + "×"
    }

    /// How many of the rows are unwatched, which the sidebar badge shows. Zero means no badge.
    static func unwatchedCount(of rows: [LibraryRow]) -> Int {
        rows.count { $0.isUnwatched }
    }

    /// The recording to play next: the oldest in-progress one, else the oldest unwatched one. Hidden and junk recordings are left out, and `status` says how far each one has been watched. Nil when nothing is left. Callers leave out the recording that is playing now.
    static func nextToWatch(in recordings: [Recording], status: (Recording) -> WatchStatus) -> Recording? {
        let entries = recordings
            .filter { !$0.isHidden && !$0.isJunk }
            .sorted { ($0.start, $0.id) < ($1.start, $1.id) }
            .map { (recording: $0, status: status($0)) }
        let started = entries.first { entry in
            if case .inProgress = entry.status { return true }
            return false
        }
        return (started ?? entries.first { $0.status == .unwatched })?.recording
    }
}
