import Foundation
import LecternCore
import Testing
@testable import LecternApp

@Suite("Library week groups")
struct LibraryWeekGroupTests {
    /// US weeks, Sunday first, in the library's time zone.
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 1
        calendar.timeZone = LibraryListing.timeZone
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 10) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func row(_ id: Int, _ start: Date) -> LibraryRow {
        LibraryRow(id: id, displayName: "FAKE 101 · Lecture \(id)", rename: nil, subtitle: "", transcriptState: .final, isHidden: false, start: start)
    }

    /// Friday Nov 6 2026.
    private var now: Date { date(2026, 11, 6) }

    @Test func rowsFallIntoTheirWeeksInOrder() {
        let rows = [
            row(5, date(2026, 11, 5)),
            row(4, date(2026, 11, 3)),
            row(3, date(2026, 10, 30)),
            row(2, date(2026, 10, 20)),
            row(1, date(2026, 10, 1)),
        ]
        let groups = LibraryListing.weekGroups(rows, now: now, calendar: calendar)
        #expect(groups.map(\.title) == ["This Week", "Last Week", "Oct 18 – 24", "Sep 27 – Oct 3"])
        #expect(groups.map { $0.rows.map(\.id) } == [[5, 4], [3], [2], [1]])
    }

    @Test func sundayStartsANewWeekAndSaturdayEndsOne() {
        let groups = LibraryListing.weekGroups([row(2, date(2026, 11, 1)), row(1, date(2026, 10, 31))], now: now, calendar: calendar)
        #expect(groups.map(\.title) == ["This Week", "Last Week"])
    }

    @Test func aWeekFromAnotherYearNamesTheYear() {
        let groups = LibraryListing.weekGroups([row(1, date(2025, 9, 3))], now: now, calendar: calendar)
        #expect(groups.map(\.title) == ["Aug 31 – Sep 6, 2025"])
    }

    @Test func noRowsMeansNoGroups() {
        #expect(LibraryListing.weekGroups([], now: now, calendar: calendar).isEmpty)
    }
}
