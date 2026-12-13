import Foundation
import LecternCore

/// Matches an old discussion to the Leccap recordings of its section by calendar day (T-23). Pure: it reads only the recordings it is given, and it makes no network calls.
///
/// The old folders don't record sections, so a discussion filed under `section(n)` is matched to the recordings of section `n` on its day in America/Detroit. Junk recordings don't count, hidden ones do, and lecture recordings and other courses never match.
struct DiscussionSectionMatch: Equatable {
    /// How many recordings of the section are on the day, with junk left out.
    let count: Int
    /// The one recording on the day, or nil when there are none or several.
    let recording: Recording?
    /// The section the discussion is filed under.
    let section: String
    /// The Detroit calendar day of the discussion, such as `2030-09-03`.
    let day: String

    /// Matches a discussion on `date` to `recordings` of `section` in the course `courseID`.
    init(date: Date, section: String, courseID: Int, recordings: [Recording]) {
        let day = LibraryFormat.day(date)
        self.section = section
        self.day = day
        let matches = recordings.filter { recording in
            recording.courseID == courseID
                && recording.kind == .discussion
                && recording.section == section
                && !recording.isJunk
                && LibraryFormat.day(recording.start) == day
        }
        count = matches.count
        recording = matches.count == 1 ? matches[0] : nil
    }

    /// The reason the discussion is unmatched, or nil when exactly one recording matches. Zero and two or more are both unmatched, so nothing is guessed.
    var unmatchedReason: String? {
        switch count {
        case 1:
            return nil
        case 0:
            return "no recording of section \(section) on \(day) to match by date"
        default:
            return "\(count) recordings of section \(section) on \(day), so the date doesn't pick one"
        }
    }
}
