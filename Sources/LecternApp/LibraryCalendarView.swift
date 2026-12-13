import LecternPlayer
import SwiftUI

/// The library as a month calendar: each recording on the day it was recorded, marked by how far it's been watched. Clicking one opens it; right-clicking gives the same menu as the list.
struct LibraryCalendarView<Menu: View>: View {
    let rows: [LibraryRow]
    /// Course codes and colours for the key, when more than one course is on show; empty for one course.
    let courses: [(code: String, color: Color)]
    let courseColor: (Int) -> Color
    let open: (Int) -> Void
    @ViewBuilder let menu: (LibraryRow) -> Menu

    /// Any day in the month on show.
    @State private var month = Date.now
    private let calendar = LibraryCalendar.calendar

    var body: some View {
        let byDay = LibraryCalendar.rowsByDay(rows, calendar: calendar)
        let days = LibraryCalendar.days(inMonthOf: month, calendar: calendar)
        VStack(spacing: 0) {
            header
            weekdayNames
            Divider()
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                    ForEach(days, id: \.self) { day in
                        dayCell(day, rows: byDay[calendar.startOfDay(for: day)] ?? [])
                    }
                }
            }
            Divider()
            legend
        }
    }

    private var header: some View {
        HStack {
            Text(month.formatted(.dateTime.month(.wide).year()))
                .font(.title2.weight(.semibold))
            Spacer()
            Button("Previous Month", systemImage: "chevron.left") { moveMonth(by: -1) }
                .keyboardShortcut(.leftArrow, modifiers: .command)
                .help("Previous month (⌘←)")
            Button("Today") { month = .now }
                .disabled(calendar.isDate(month, equalTo: .now, toGranularity: .month))
            Button("Next Month", systemImage: "chevron.right") { moveMonth(by: 1) }
                .keyboardShortcut(.rightArrow, modifiers: .command)
                .help("Next month (⌘→)")
        }
        .labelStyle(.iconOnly)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var weekdayNames: some View {
        let symbols = calendar.shortWeekdaySymbols
        let ordered = Array(symbols[(calendar.firstWeekday - 1)...] + symbols[..<(calendar.firstWeekday - 1)])
        return HStack(spacing: 0) {
            ForEach(ordered, id: \.self) { name in
                Text(name.uppercased())
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.bottom, 4)
    }

    private func dayCell(_ day: Date, rows: [LibraryRow]) -> some View {
        let inMonth = calendar.isDate(day, equalTo: month, toGranularity: .month)
        let isToday = calendar.isDateInToday(day)
        return VStack(alignment: .leading, spacing: 3) {
            Text(day.formatted(.dateTime.day()))
                .font(.callout.weight(isToday ? .bold : .regular))
                .foregroundStyle(isToday ? AnyShapeStyle(Color.white) : inMonth ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
                .frame(minWidth: 22, minHeight: 22)
                .background(Circle().fill(isToday ? Color.accentColor : .clear))
            ForEach(rows) { row in
                chip(row)
            }
            Spacer(minLength: 0)
        }
        .padding(4)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(inMonth ? Color.clear : Color.secondary.opacity(0.06))
        .overlay(alignment: .trailing) { Rectangle().fill(.separator).frame(width: 0.5) }
        .overlay(alignment: .bottom) { Rectangle().fill(.separator).frame(height: 0.5) }
    }

    /// One recording on its day. Unwatched ones stand out; watched ones fade back.
    private func chip(_ row: LibraryRow) -> some View {
        Button { open(row.id) } label: {
            HStack(spacing: 4) {
                WatchSymbol(status: row.watch)
                Text(courses.isEmpty ? LibraryCalendar.shortName(row) : "\(courseNumber(row)) \(LibraryCalendar.shortName(row))")
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .font(.caption)
            .foregroundStyle(row.watch == .watched ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
            .padding(.horizontal, 5)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(chipBackground(row.watch), in: RoundedRectangle(cornerRadius: 4))
            .overlay(alignment: .leading) {
                // The course's colour, so classes are told apart on a shared calendar.
                if !courses.isEmpty {
                    UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 4)
                        .fill(courseColor(row.courseID))
                        .frame(width: 3)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(row.isHidden ? 0.5 : 1)
        .help("\(row.displayName)\n\(row.subtitle)\n\(WatchSymbol.text(for: row.watch)). Click to open.")
        .contextMenu { menu(row) }
    }

    /// `301` from `DEMO 301`, to name the course in a small space.
    private func courseNumber(_ row: LibraryRow) -> String {
        row.courseCode.split(separator: " ").last.map(String.init) ?? row.courseCode
    }

    private func chipBackground(_ status: WatchStatus) -> Color {
        switch status {
        case .unwatched: Color.accentColor.opacity(0.28)
        case .inProgress: Color.accentColor.opacity(0.14)
        case .watched: Color.secondary.opacity(0.12)
        }
    }

    private var legend: some View {
        HStack(spacing: 16) {
            ForEach(courses, id: \.code) { course in
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 1.5).fill(course.color).frame(width: 3, height: 12)
                    Text(course.code)
                }
            }
            if !courses.isEmpty { Divider().frame(height: 12) }
            ForEach([WatchStatus.unwatched, .inProgress(0.5), .watched], id: \.self) { status in
                HStack(spacing: 5) {
                    WatchSymbol(status: status)
                    Text(status == .inProgress(0.5) ? "Started" : WatchSymbol.text(for: status))
                }
            }
            Spacer()
            Text("Click to open · right-click to mark watched")
                .foregroundStyle(.secondary)
        }
        .font(.caption)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func moveMonth(by months: Int) {
        month = calendar.date(byAdding: .month, value: months, to: month) ?? month
    }
}
