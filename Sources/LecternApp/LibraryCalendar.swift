import Foundation

/// The month grid behind the library's calendar: which days show, and which recordings fall on each.
enum LibraryCalendar {
    /// Gregorian, in the course's time zone, starting weeks on the owner's usual first weekday.
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = LibraryListing.timeZone
        calendar.firstWeekday = Calendar.current.firstWeekday
        return calendar
    }

    /// The days to draw for the month holding `date`: whole weeks, from the week of the 1st to the week of the last day.
    static func days(inMonthOf date: Date, calendar: Calendar) -> [Date] {
        guard let month = calendar.dateInterval(of: .month, for: date),
              let length = calendar.range(of: .day, in: .month, for: date)?.count
        else { return [] }
        let lead = (calendar.component(.weekday, from: month.start) - calendar.firstWeekday + 7) % 7
        let count = Int((Double(lead + length) / 7).rounded(.up)) * 7
        return (0..<count).compactMap { calendar.date(byAdding: .day, value: $0 - lead, to: month.start) }
    }

    /// Rows grouped by the start of the day they were recorded, earliest first within a day.
    static func rowsByDay(_ rows: [LibraryRow], calendar: Calendar) -> [Date: [LibraryRow]] {
        Dictionary(grouping: rows) { calendar.startOfDay(for: $0.start) }
            .mapValues { $0.sorted { $0.start < $1.start } }
    }

    /// A name short enough for a calendar day: `Lecture 16` from `DEMO 301 · Lecture 16 · Untitled`. A rename shows whole.
    static func shortName(_ row: LibraryRow) -> String {
        if let rename = row.rename { return rename }
        let parts = row.displayName.components(separatedBy: " · ")
        return parts.count > 1 ? parts[1] : row.displayName
    }
}
