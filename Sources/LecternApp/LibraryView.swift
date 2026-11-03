import LecternCore
import SwiftUI

/// The library window: followed courses on the left, the chosen course's recordings on the right.
struct LibraryView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var openWindow
    @State private var selectedCourseID: Int?
    /// The recording being renamed, while its sheet is open.
    @State private var renaming: LibraryRow?

    var body: some View {
        @Bindable var library = app.library
        NavigationSplitView {
            List(selection: $selectedCourseID) {
                ForEach(app.followedCourses, id: \.id) { course in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(course.code).font(.headline)
                        Text(course.term).font(.caption).foregroundStyle(.secondary)
                    }
                    .tag(course.id)
                }
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 200)
        } detail: {
            detail
        }
        .toolbar {
            ToolbarItemGroup {
                Button("Check Now", systemImage: "arrow.clockwise") { app.refresh() }
                    .help("Check for new recordings, captions, and slides")
                Toggle("Show hidden", isOn: $library.showHidden)
                Toggle("Show all sections", isOn: $library.showAllSections)
            }
        }
        .onAppear {
            if selectedCourseID == nil {
                selectedCourseID = app.followedCourses.first?.id
            }
        }
        .task(id: selectedCourseID) {
            guard let selectedCourseID else { return }
            await library.load(courseID: selectedCourseID)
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

    /// The selected course's recordings. A prompt shows when no course is followed or none is selected.
    @ViewBuilder private var detail: some View {
        if app.followedCourses.isEmpty {
            ContentUnavailableView(
                "No courses followed",
                systemImage: "books.vertical",
                description: Text("Follow a course in Settings to see its recordings.")
            )
        } else if let course = app.followedCourses.first(where: { $0.id == selectedCourseID }) {
            let rows = app.library.rows(for: course)
            VStack(alignment: .leading, spacing: 0) {
                if let message = app.library.errorMessage {
                    Text(message).foregroundStyle(.red).padding(10)
                }
                if rows.isEmpty {
                    ContentUnavailableView(
                        "No recordings to show",
                        systemImage: "tray",
                        description: Text("Hidden recordings are left out unless you choose Show hidden.")
                    )
                } else {
                    List(rows) { row in
                        recordingRow(row)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) { openWindow(id: "player", value: row.id) }
                            .contextMenu {
                                Button("Open") { openWindow(id: "player", value: row.id) }
                                Button("Rename…") { renaming = row }
                                Button(row.isHidden ? "Show" : "Hide") {
                                    Task { await app.library.setHidden(!row.isHidden, recordingID: row.id) }
                                }
                            }
                    }
                }
            }
        } else {
            ContentUnavailableView("Choose a course", systemImage: "books.vertical")
        }
    }

    /// One recording: its standard name and subtitle, with its transcript state on the right.
    private func recordingRow(_ row: LibraryRow) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.displayName)
                Text(row.subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if row.isHidden {
                Text("Hidden").font(.caption).foregroundStyle(.secondary)
            }
            Text(transcriptLabel(row.transcriptState)).font(.caption).foregroundStyle(.secondary)
        }
        .opacity(row.isHidden ? 0.5 : 1)
    }

    /// Words for how far a transcript has got.
    private func transcriptLabel(_ state: TranscriptState) -> String {
        switch state {
        case .none: "No transcript"
        case .temporary: "Temporary transcript"
        case .final: "Final transcript"
        }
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
