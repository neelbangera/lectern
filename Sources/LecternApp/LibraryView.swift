import LecternCore
import LecternPlayer
import SwiftUI

/// What the sidebar has chosen: every followed course together, or one.
enum LibrarySelection: Hashable {
    case allCourses
    case course(Int)
}

/// The library window: All Courses and the followed courses on the left, their recordings on the right.
struct LibraryView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var openWindow
    @Environment(PlayerWindowState.self) private var playerWindow
    @State private var selection: LibrarySelection? = .allCourses
    /// The recording being renamed, while its sheet is open.
    @State private var renaming: LibraryRow?
    /// The selected recordings, so several can be marked watched at once.
    @State private var selectedRows: Set<Int> = []
    /// Whether recordings show as a list or on a month calendar. Remembered between launches.
    @AppStorage("libraryShowsCalendar") private var showsCalendar = false

    var body: some View {
        @Bindable var library = app.library
        NavigationSplitView {
            List(selection: $selection) {
                if app.followedCourses.count > 1 {
                    Label("All Courses", systemImage: "square.stack")
                        .font(.headline)
                        .tag(LibrarySelection.allCourses)
                }
                ForEach(app.followedCourses, id: \.id) { course in
                    HStack(spacing: 8) {
                        Circle().fill(courseColor(course.id)).frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(course.code).font(.headline)
                            Text(course.term).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    // Zero shows no badge.
                    .badge(app.library.sidebarUnwatchedCount(for: course))
                    .contextMenu {
                        Picker("Colour", selection: colorBinding(course.id)) {
                            ForEach(CourseColor.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    // Last, so the list sees the tag and the row can be selected.
                    .tag(LibrarySelection.course(course.id))
                }
            }
            // Selectable text would take the click from the row.
            .textSelection(.disabled)
            .navigationSplitViewColumnWidth(min: 170, ideal: 200)
        } detail: {
            detail
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Picker("View", selection: $showsCalendar) {
                    Label("List", systemImage: "list.bullet").tag(false)
                    Label("Calendar", systemImage: "calendar").tag(true)
                }
                .pickerStyle(.segmented)
                .help("Show recordings as a list or on a calendar")
            }
            ToolbarItem(placement: .principal) {
                Picker("Show", selection: $library.kindFilter) {
                    Text("All").tag(RecordingKind?.none)
                    Text("Lectures").tag(RecordingKind?.some(.lecture))
                    Text("Discussions").tag(RecordingKind?.some(.discussion))
                }
                .pickerStyle(.segmented)
                .help("Show only lectures or only discussions")
            }
            ToolbarItemGroup {
                Button("Play Next", systemImage: "forward.end", action: playNextInCourse)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(nextInCourseID == nil)
                    .help(nextInCourseID == nil
                        ? "Choose one course with something left to watch"
                        : "Play the next unwatched recording of this course (⌘↩)")
                // The list toggles and Check Now share one menu, so the toolbar keeps to the common actions.
                Menu("View", systemImage: "line.3.horizontal.decrease") {
                    Toggle("Unwatched Only", isOn: $library.unwatchedOnly)
                    Toggle("Show Hidden", isOn: $library.showHidden)
                    Toggle("Show All Sections", isOn: $library.showAllSections)
                    Divider()
                    Button("Check Now") { app.refresh() }
                        .keyboardShortcut("r", modifiers: .command)
                }
                .help("Filter the list, or check for new recordings, captions, and slides (⌘R)")
                SettingsLink {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("Open Settings (⌘,)")
            }
        }
        .task(id: LoadKey(selection: selection, followed: app.followedCourses.map(\.id))) {
            guard !shownCourses.isEmpty else { return }
            selectedRows = []
            // Every followed course loads, not only the shown ones, so the sidebar badges count them all.
            await library.load(courseIDs: app.followedCourses.map(\.id))
        }
        // The player saves positions in the same defaults; this catches them when it pauses or closes.
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: RunLoop.main)) { _ in
            library.watchPositionsChanged()
        }
        .sheet(item: $renaming) { row in
            RenameSheet(
                row: row,
                onSave: { name in
                    renaming = nil
                    Task { await app.library.rename(recordingID: row.id, to: name) }
                },
                onCancel: { renaming = nil }
            )
        }
    }

    /// The courses on show: all followed ones, or the one chosen. A single followed course is shown on its own.
    private var shownCourses: [Course] {
        switch selection {
        case .course(let id): app.followedCourses.filter { $0.id == id }
        case .allCourses, nil: app.followedCourses
        }
    }

    /// The one course on show, when exactly one is: a sidebar course, or the only followed course under All Courses.
    private var singleCourse: Course? {
        let courses = shownCourses
        return courses.count == 1 ? courses.first : nil
    }

    /// The recording Play Next opens: the next to watch among the recordings the list shows for the single course on show. Nil when no single course is shown or nothing is left.
    private var nextInCourseID: Int? {
        guard let course = singleCourse else { return nil }
        let statuses = Dictionary(
            app.library.rows(for: [course]).map { ($0.id, $0.watch) },
            uniquingKeysWith: { first, _ in first }
        )
        let candidates = app.library.recordings.filter { statuses[$0.id] != nil }
        return LibraryListing.nextToWatch(in: candidates, status: { statuses[$0.id] ?? .unwatched })?.id
    }

    /// Opens the next recording of the single course on show in the player window.
    private func playNextInCourse() {
        if let recordingID = nextInCourseID {
            openRecording(recordingID)
        }
    }

    /// Shows a recording in the player window, replacing the one it shows, and brings that window forward.
    /// Vim-style keys for the recording list: j and k move the selection, Return plays, x toggles watched, g and G go to the ends.
    private func listKey(_ press: KeyPress, _ rows: [LibraryRow], _ proxy: ScrollViewProxy) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        if press.key == .return {
            // One player window, so Return opens the topmost selected recording, as a double-click does.
            guard let row = rows.first(where: { selectedRows.contains($0.id) }) else { return .ignored }
            openRecording(row.id)
            return .handled
        }
        switch press.characters {
        case "j", "k":
            let selected = rows.indices.filter { selectedRows.contains(rows[$0].id) }
            let down = press.characters == "j"
            if let next = ListHighlight.moved(from: down ? selected.last : selected.first, by: down ? 1 : -1, count: rows.count) {
                select(rows[next], proxy)
            }
        case "g":
            if let row = rows.first { select(row, proxy) }
        case "G":
            if let row = rows.last { select(row, proxy) }
        case "x", "X":
            let chosen = rows.filter { selectedRows.contains($0.id) }
            guard !chosen.isEmpty else { return .ignored }
            // As the context menu does: mark them all watched unless every one already is.
            app.library.setWatched(!chosen.allSatisfy { $0.watch == .watched }, recordingIDs: chosen.map(\.id))
        default:
            return .ignored
        }
        return .handled
    }

    /// Makes one row the whole selection and scrolls it into view.
    private func select(_ row: LibraryRow, _ proxy: ScrollViewProxy) {
        selectedRows = [row.id]
        proxy.scrollTo(row.id, anchor: .center)
    }

    private func openRecording(_ recordingID: Int) {
        playerWindow.recordingID = recordingID
        openWindow(id: "player")
    }

    /// Each course's colour, as the owner chose it or as it was first given.
    private func courseColor(_ courseID: Int) -> Color {
        app.courseColor(courseID)
    }

    /// A course's saved colour, for its menu.
    private func colorBinding(_ courseID: Int) -> Binding<CourseColor> {
        Binding(
            get: { app.courseColors[courseID] ?? CourseColor.allCases[0] },
            set: { app.setCourseColor($0, courseID: courseID) }
        )
    }

    /// The recordings of the courses on show. A prompt shows when no course is followed.
    @ViewBuilder private var detail: some View {
        if app.followedCourses.isEmpty {
            ContentUnavailableView(
                "No courses followed",
                systemImage: "books.vertical",
                description: Text("Follow a course in Settings to see its recordings.")
            )
        } else if !shownCourses.isEmpty {
            let courses = shownCourses
            let rows = app.library.rows(for: courses)
            VStack(alignment: .leading, spacing: 0) {
                if let message = app.library.errorMessage {
                    Text(message).foregroundStyle(.red).padding(10)
                }
                if showsCalendar {
                    // An empty month still shows, so the calendar can be paged through.
                    LibraryCalendarView(
                        rows: rows,
                        courses: courses.count > 1 ? courses.map { ($0.code, courseColor($0.id)) } : [],
                        courseColor: courseColor,
                        open: { openRecording($0) }
                    ) { row in
                        recordingMenu(for: [row.id], in: rows)
                    }
                } else if rows.isEmpty {
                    ContentUnavailableView(
                        app.library.unwatchedOnly ? "All caught up" : "No recordings to show",
                        systemImage: app.library.unwatchedOnly ? "checkmark.circle" : "tray",
                        description: Text(app.library.unwatchedOnly
                            ? "You've watched everything here. Turn off Unwatched only to see it all."
                            : "Hidden recordings are left out unless you choose Show hidden.")
                    )
                } else {
                    ScrollViewReader { proxy in
                        List(selection: $selectedRows) {
                            ForEach(LibraryListing.weekGroups(rows)) { week in
                                Section {
                                    ForEach(week.rows) { row in
                                        recordingRow(row, showsCourse: courses.count > 1)
                                            .id(row.id)
                                    }
                                } header: {
                                    weekHeader(week)
                                }
                            }
                        }
                        .contextMenu(forSelectionType: Int.self) { ids in
                            recordingMenu(for: ids, in: rows)
                        } primaryAction: { ids in
                            // One player window, so a double-click opens the topmost selected recording.
                            if let row = rows.first(where: { ids.contains($0.id) }) {
                                openRecording(row.id)
                            }
                        }
                        // Selectable text would take the click from the row, so ⌘C copies the selected rows' names instead.
                        .textSelection(.disabled)
                        .copyable(rows.filter { selectedRows.contains($0.id) }.map(\.displayName))
                        .onKeyPress { press in listKey(press, rows, proxy) }
                    }
                }
            }
        } else {
            ContentUnavailableView("Choose a course", systemImage: "books.vertical")
        }
    }

    /// Reloads when the sidebar choice or the followed courses change.
    private struct LoadKey: Hashable {
        let selection: LibrarySelection?
        let followed: [Int]
    }

    /// The right-click menu for the clicked recording, or for every selected one when the click was on the selection.
    @ViewBuilder private func recordingMenu(for ids: Set<Int>, in rows: [LibraryRow]) -> some View {
        let chosen = rows.filter { ids.contains($0.id) }
        if !chosen.isEmpty {
            // The player window shows one recording, so several selected open only the topmost.
            Button("Open") {
                if let row = chosen.first { openRecording(row.id) }
            }
            Divider()
            if chosen.contains(where: \.isUnwatched) {
                Button(chosen.count == 1 ? "Mark as Watched" : "Mark \(chosen.count) as Watched") {
                    app.library.setWatched(true, recordingIDs: chosen.map(\.id))
                }
            }
            if chosen.contains(where: { $0.watch != .unwatched }) {
                Button(chosen.count == 1 ? "Mark as Unwatched" : "Mark \(chosen.count) as Unwatched") {
                    app.library.setWatched(false, recordingIDs: chosen.map(\.id))
                }
            }
            // Catching up: everything older in the same course, as the list shows it.
            if chosen.count == 1, let row = chosen.first {
                let older = rows.filter { $0.courseID == row.courseID && $0.start <= row.start }
                if older.count > 1 {
                    Button("Mark This and All Older \(row.courseCode) as Watched") {
                        app.library.setWatched(true, recordingIDs: older.map(\.id))
                    }
                }
            }
            if chosen.count == 1, let row = chosen.first {
                Divider()
                Button("Rename…") { renaming = row }
                Button(row.isHidden ? "Show" : "Hide") {
                    Task { await app.library.setHidden(!row.isHidden, recordingID: row.id) }
                }
            }
        }
    }

    /// A week's title. Clicking or right-clicking it offers to mark every recording of the week watched or unwatched.
    private func weekHeader(_ week: WeekGroup) -> some View {
        let ids = week.rows.map(\.id)
        let options = Group {
            if week.rows.contains(where: \.isUnwatched) {
                Button("Mark Week as Watched") { app.library.setWatched(true, recordingIDs: ids) }
            }
            if week.rows.contains(where: { $0.watch != .unwatched }) {
                Button("Mark Week as Unwatched") { app.library.setWatched(false, recordingIDs: ids) }
            }
        }
        return Menu {
            options
        } label: {
            Text(week.title)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .contextMenu { options }
    }

    /// One recording: a watch mark, its name and subtitle, with its length on the right, and its transcript state when it isn't final. `showsCourse` is true when several courses are on show, which adds the course's colour bar and code.
    private func recordingRow(_ row: LibraryRow, showsCourse: Bool) -> some View {
        HStack(alignment: .center) {
            if showsCourse {
                RoundedRectangle(cornerRadius: 1.5).fill(courseColor(row.courseID)).frame(width: 3, height: 28)
            }
            WatchMark(status: row.watch) {
                app.library.setWatched(row.watch != .watched, recordingIDs: [row.id])
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(LibraryListing.shortName(row, showsCourse: showsCourse))
                Text(row.subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if row.isHidden {
                Text("Hidden").font(.caption).foregroundStyle(.secondary)
            }
            // Only the exceptions are labelled, so they stand out in primary text.
            if let note = LibraryListing.transcriptNote(row.transcriptState) {
                Text(note).font(.caption)
            }
            if let length = LibraryListing.lengthLabel(duration: row.duration, status: row.watch, speed: row.savedSpeed) {
                Text(length).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .opacity(row.isHidden ? 0.5 : 1)
    }
}

/// A blue dot for unwatched, a progress ring for started, a check for watched. Clicking it marks the recording watched, or a watched one unwatched.
private struct WatchMark: View {
    let status: WatchStatus
    let toggle: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: toggle) {
            WatchSymbol(status: status)
                .frame(width: 18, height: 18)
                .background(Circle().fill(.quaternary).opacity(hovering ? 1 : 0))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(status == .watched ? "Watched. Click to mark as unwatched." : "\(WatchSymbol.text(for: status)). Click to mark as watched.")
        .accessibilityLabel(status == .watched ? "Mark as unwatched" : "Mark as watched")
    }
}

/// A blue dot for unwatched, a progress ring for started, a check for watched.
struct WatchSymbol: View {
    let status: WatchStatus

    /// Words for a status, such as `40% watched`.
    static func text(for status: WatchStatus) -> String {
        switch status {
        case .unwatched: "Unwatched"
        case .inProgress(let fraction): "\(Int((fraction * 100).rounded()))% watched"
        case .watched: "Watched"
        }
    }

    var body: some View {
        Group {
            switch status {
            case .unwatched:
                Circle().fill(Color.accentColor).frame(width: 8, height: 8)
            case .inProgress(let fraction):
                ZStack {
                    Circle().stroke(Color.secondary.opacity(0.3), lineWidth: 2)
                    Circle().trim(from: 0, to: fraction)
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 11, height: 11)
            case .watched:
                Image(systemName: "checkmark")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: 14)
    }
}

/// Asks for a recording's new name. The field starts with the owner's current rename, and blank text clears it.
private struct RenameSheet: View {
    let onSave: (String) -> Void
    let onCancel: () -> Void
    @State private var name: String

    init(row: LibraryRow, onSave: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
        self.onSave = onSave
        self.onCancel = onCancel
        _name = State(initialValue: row.rename ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Rename Recording").font(.headline)
            TextField("Name", text: $name, prompt: Text("Standard name"))
                .onSubmit { onSave(name) }
            Text("Leave the name empty to show the standard name again.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Save") { onSave(name) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 360)
    }
}
