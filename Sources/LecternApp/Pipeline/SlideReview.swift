import LecternCore
import LecternSlides

/// What one slide sync of a course leaves for the owner: decks whose names need a check, and files that didn't sync. An empty review clears the course's banner.
struct SlideReview: Hashable, Sendable {
    /// The course, so the app keeps one review per course.
    let courseID: Int
    /// The course code, for the banner text.
    let code: String
    /// File names of decks whose names need the owner's check.
    let needsReview: [String]
    /// Each file that didn't sync: its name, then the fixed reason in parentheses.
    let issues: [String]

    /// Whether nothing needs the owner's attention.
    var isEmpty: Bool {
        needsReview.isEmpty && issues.isEmpty
    }
}

extension SlideReview {
    /// The review for one sync of `course`. Only file names and fixed error text are kept.
    init(course: Course, report: SlideSyncReport) {
        self.init(
            courseID: course.id,
            code: course.code,
            needsReview: report.needsReview.map(\.fileName),
            issues: report.issues.map { "\($0.fileName) (\($0.error.errorDescription ?? ""))" }
        )
    }
}
