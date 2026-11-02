#if DEBUG
import Foundation
import LecternCore

/// Clearly fake courses and recordings for development runs. Nothing here comes from Canvas or Leccap.
struct SampleCatalog: LectureCatalog {
    func discover() async throws -> [CatalogCourse] {
        [
            CatalogCourse(
                course: Course(
                    id: 9001, code: "FAKE 101", slug: "fake101", term: "Sample Term",
                    termSlug: "sample-term", sitekey: "sample-site-1", isFollowed: false
                ),
                recordings: [
                    lecture(90011, "01 Sample Topic One, Sample Instructor", courseID: 9001, day: 4, hour: 12, state: .final),
                    lecture(90012, "02 Sample Topic Two", courseID: 9001, day: 6, hour: 12, state: .temporary),
                    lecture(90013, "Lecture recorded on 9/11/2001", courseID: 9001, day: 11, hour: 12),
                    discussion(90014, "1 Sample Problem Set", section: "011", courseID: 9001, day: 10, hour: 12),
                    discussion(90015, "2 Sample Worked Example", section: "011", courseID: 9001, day: 17, hour: 12),
                    discussion(90016, "1 Sample Problem Set", section: "012", courseID: 9001, day: 14, hour: 12),
                    discussion(90017, "DISREGARD -- Empty Discussion", section: "012", courseID: 9001, day: 21, hour: 12, isJunk: true),
                ]
            ),
            CatalogCourse(
                course: Course(
                    id: 9002, code: "FAKE 202", slug: "fake202", term: "Sample Term",
                    termSlug: "sample-term", sitekey: "sample-site-2", isFollowed: false
                ),
                recordings: [
                    lecture(90021, "01 Sample Intro, Sample Instructor", courseID: 9002, day: 5, hour: 10),
                    lecture(90022, "02 Sample Next Steps", courseID: 9002, day: 7, hour: 10, state: .final),
                ]
            ),
        ]
    }

    /// A fake lecture on a sample day in September 2001, Eastern time.
    private func lecture(
        _ id: Int, _ title: String, courseID: Int, day: Int, hour: Int, state: TranscriptState = .none
    ) -> Recording {
        Recording(
            id: id, playerKey: "sample-key-\(id)", courseID: courseID, rawTitle: title,
            fileUnder: "Lecture - 001", start: sampleDate(day: day, hour: hour), duration: 3_000,
            kind: .lecture, transcriptState: state
        )
    }

    /// A fake discussion meeting in one section. `isJunk` marks a recording Leccap lists as empty.
    private func discussion(
        _ id: Int, _ title: String, section: String, courseID: Int, day: Int, hour: Int, isJunk: Bool = false
    ) -> Recording {
        Recording(
            id: id, playerKey: "sample-key-\(id)", courseID: courseID, rawTitle: title,
            fileUnder: "Discussion - \(section)", start: sampleDate(day: day, hour: hour), duration: 3_000,
            kind: .discussion, section: section, isJunk: isJunk
        )
    }

    /// A sample start time on a day in September 2001, Eastern time.
    private func sampleDate(day: Int, hour: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Detroit") ?? .current
        let parts = DateComponents(year: 2001, month: 9, day: day, hour: hour, minute: 30)
        return calendar.date(from: parts) ?? .distantPast
    }
}
#endif
