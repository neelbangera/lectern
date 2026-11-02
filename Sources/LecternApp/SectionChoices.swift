import Foundation
import LecternCore

/// Choices and labels for a course's discussion sections, shared by onboarding and Settings.
enum SectionChoices {
    /// The choices offered for a course: all sections, none, then each discussion section.
    static func options(for sections: [CourseSection]) -> [DiscussionChoice] {
        [.all, .none] + discussions(in: sections).map { .section($0.number) }
    }

    /// The label for a choice, such as `All sections` or `012 · Fri 12:30`.
    static func title(for choice: DiscussionChoice, in sections: [CourseSection]) -> String {
        switch choice {
        case .all:
            "All sections"
        case .none:
            "None (lectures only)"
        case .section(let number):
            discussions(in: sections).first { $0.number == number }.map { label(for: $0) } ?? number
        }
    }

    /// One discussion section, such as `012 · Fri 12:30` or `011 · Mon/Thu 12:30`.
    static func label(for section: CourseSection) -> String {
        let days = section.usualWeekdays.map { String($0.rawValue.prefix(3)).capitalized }.joined(separator: "/")
        let time = section.usualStart.map { String(format: "%02d:%02d", $0.hour, $0.minute) }
        let when = [days.isEmpty ? nil : days, time].compactMap { $0 }.joined(separator: " ")
        return [section.number, when].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The discussion sections among a course's sections.
    private static func discussions(in sections: [CourseSection]) -> [CourseSection] {
        sections.filter { $0.kind == .discussion }
    }
}
