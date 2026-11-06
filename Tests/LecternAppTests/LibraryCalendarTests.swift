import Foundation
import Testing
@testable import LecternApp

@Suite("Library calendar")
struct LibraryCalendarTests {
    private var calendar: Calendar {
        var calendar = LibraryCalendar.calendar
        calendar.firstWeekday = 1
        return calendar
    }

    private func date(_ text: String) -> Date {
        try! Date(text, strategy: .iso8601)
    }

    private func row(id: Int, name: String, start: String, rename: String? = nil) -> LibraryRow {
        LibraryRow(
            id: id, displayName: rename ?? name, rename: rename, subtitle: "",
            transcriptState: .none, isHidden: false, start: date(start)
        )
    }

    @Test("A month is drawn as whole weeks, starting on the first weekday")
    func monthGrid() {
        // November 2026 starts on a Sunday and has 30 days: five weeks.
        let days = LibraryCalendar.days(inMonthOf: date("2026-11-15T12:00:00Z"), calendar: calendar)
        #expect(days.count == 35)
        #expect(calendar.component(.day, from: days[0]) == 1)
        // October 2026 starts on a Thursday, so the grid opens with four September days.
        let october = LibraryCalendar.days(inMonthOf: date("2026-10-15T12:00:00Z"), calendar: calendar)
        #expect(october.count == 35)
        #expect(calendar.component(.day, from: october[0]) == 27)
        #expect(calendar.component(.day, from: october[4]) == 1)
    }

    @Test("Recordings fall on their local day, earliest first")
    func groupsByLocalDay() {
        // 02:00 UTC on Nov 4 is the evening of Nov 3 in Detroit.
        let rows = [
            row(id: 2, name: "FAKE 101 · Discussion 06 · Untitled", start: "2026-11-04T02:00:00Z"),
            row(id: 1, name: "FAKE 101 · Lecture 16 · Untitled", start: "2026-11-03T14:00:00Z"),
        ]
        let byDay = LibraryCalendar.rowsByDay(rows, calendar: calendar)
        let day = calendar.startOfDay(for: date("2026-11-03T14:00:00Z"))
        #expect(byDay.count == 1)
        #expect(byDay[day]?.map(\.id) == [1, 2])
    }

    @Test("Short names drop the course code and topic, and keep a rename whole")
    func shortNames() {
        #expect(LibraryCalendar.shortName(row(id: 1, name: "FAKE 101 · Lecture 16 · Untitled", start: "2026-11-03T14:00:00Z")) == "Lecture 16")
        #expect(LibraryCalendar.shortName(row(id: 2, name: "", start: "2026-11-03T14:00:00Z", rename: "Exam review")) == "Exam review")
    }
}
