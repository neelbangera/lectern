import Foundation

/// Rules for a course's sections: usual meeting times, when a choice is needed, new sections, and which recordings a choice keeps.
public enum SectionRules {
    /// Usual weekdays and start of each lecture and discussion section, in section-number order.
    ///
    /// A weekday is usual when it comes up more than half as often as the most common one, so a Tue/Thu lecture keeps both days and a one-off makeup is dropped. The start is the most common one, with a tie going to the earlier meeting. Junk and recordings without a section are skipped. Local times use `timeZone`, America/Detroit unless one is passed in.
    public static func sections(
        in recordings: [Recording],
        timeZone: TimeZone = TimeZone(identifier: "America/Detroit") ?? .current
    ) -> [CourseSection] {
        let meetings = recordings.sorted { $0.start < $1.start }.filter { !$0.isJunk }
        let bySection = Dictionary(grouping: meetings, by: \.section)
        return bySection.compactMap { number, sectionMeetings -> CourseSection? in
            guard let number, let kind = sectionMeetings.first?.kind else { return nil }
            let starts = sectionMeetings.map { localStart($0.start, in: timeZone) }
            return CourseSection(
                number: number,
                kind: kind,
                usualWeekdays: usualWeekdays(starts.map { $0.weekday }),
                usualStart: mode(starts.map { $0.time })
            )
        }
        .sorted { $0.number < $1.number }
    }

    /// Whether a course has more than one discussion section, so the owner has to pick one.
    public static func needsSectionChoice(_ sections: [CourseSection]) -> Bool {
        sections.filter { $0.kind == .discussion }.count > 1
    }

    /// Discussion sections in `current` whose numbers were not in `offered`, such as a section that appeared since the owner was asked.
    public static func newSections(_ current: [CourseSection], offered: [CourseSection]) -> [CourseSection] {
        let offeredNumbers = Set(offered.map(\.number))
        return current.filter { $0.kind == .discussion && !offeredNumbers.contains($0.number) }
    }

    /// Recordings a course shows, processes, and publishes under a discussion choice, in input order.
    ///
    /// Lectures always pass and junk never does. A discussion passes for `all`, or for the chosen section only; `none` passes no discussion.
    public static func visibleRecordings(_ recordings: [NamedRecording], choice: DiscussionChoice) -> [NamedRecording] {
        recordings.filter { recording in
            guard !recording.isJunk else { return false }
            switch recording.kind {
            case .lecture:
                return true
            case .discussion:
                switch choice {
                case .all: return true
                case .none: return false
                case .section(let number): return recording.section == number
                }
            }
        }
    }

    /// Weekday and local start time of a meeting in `timeZone`.
    private static func localStart(_ date: Date, in timeZone: TimeZone) -> (weekday: Weekday, time: ClockTime) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        // Calendar weekdays start at 1 for Sunday.
        let weekdays: [Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
        let weekday = weekdays[(parts.weekday ?? 1) - 1]
        return (weekday, ClockTime(hour: parts.hour ?? 0, minute: parts.minute ?? 0))
    }

    /// Weekdays seen more than half as often as the most common one, Monday first.
    private static func usualWeekdays(_ weekdays: [Weekday]) -> [Weekday] {
        let counts = weekdays.reduce(into: [Weekday: Int]()) { $0[$1, default: 0] += 1 }
        let top = counts.values.max() ?? 0
        return Weekday.allCases.filter { (counts[$0] ?? 0) * 2 > top }
    }

    /// The most common value; a tie goes to whichever appears first.
    private static func mode<Value: Hashable>(_ values: [Value]) -> Value? {
        let counts = values.reduce(into: [Value: Int]()) { $0[$1, default: 0] += 1 }
        let top = counts.values.max()
        return values.first { counts[$0] == top }
    }
}
