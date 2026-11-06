import LecternCore
import SwiftUI

/// Settings: the two sign-ins, the library folder and GitHub repository, which courses are followed, and each course's colour, discussion section, and slide folder.
struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @State private var folders: [SlideFolder] = []
    @State private var libraryFolder = ""
    @State private var repository = ""
    @State private var libraryError: String?
    @State private var importing: ImportModel?

    var body: some View {
        Form {
            Section("Accounts") {
                LabeledContent("UMich") {
                    HStack {
                        Text(app.umichSignedIn ? "Signed in" : "Signed out").foregroundStyle(.secondary)
                        if app.umichSignedIn {
                            Button("Sign Out") { app.signOutUMich() }
                        } else {
                            Button("Sign In") { Task { await app.signInUMich() } }
                        }
                    }
                }
                LabeledContent("Google Drive") {
                    HStack {
                        Text(app.googleSignedIn ? "Signed in" : "Signed out").foregroundStyle(.secondary)
                        if app.googleSignedIn {
                            Button("Sign Out") { app.signOutGoogle() }
                        } else {
                            Button("Sign In") { Task { await app.signInGoogle() } }
                        }
                    }
                }
            }
            Section("Library") {
                LabeledContent("Folder") {
                    TextField("Folder", text: $libraryFolder, prompt: Text("/path/to/lectern-library"))
                        .onSubmit(saveLibrary)
                }
                LabeledContent("GitHub") {
                    TextField("Repository", text: $repository, prompt: Text("owner/lectern-library"))
                        .onSubmit(saveLibrary)
                }
                HStack {
                    if let libraryError {
                        Text(libraryError).foregroundStyle(.red)
                    }
                    Spacer()
                    Button("Save") { saveLibrary() }
                }
                if let link = repositoryLink {
                    Link("Open lectern-library on GitHub", destination: link)
                }
                if app.librarySettings.folderPath != nil, !app.importSettled {
                    LabeledContent("Publishing waits for the import") {
                        HStack {
                            Button("Import lecture-transcripts…") { importing = ImportModel(app: app) }
                            Button("Skip Import") { app.settleImport() }
                        }
                    }
                } else if app.publishingCheckout != nil {
                    Text("Final transcripts and slides publish to this folder.").foregroundStyle(.secondary)
                }
            }
            Section("Courses") {
                if app.courses.isEmpty {
                    Text("No courses yet. Finish onboarding to add them.").foregroundStyle(.secondary)
                }
                ForEach(app.courses, id: \.id) { course in
                    Toggle("\(course.code) · \(course.term)", isOn: followBinding(course))
                }
            }
            ForEach(app.courses.filter(\.isFollowed), id: \.id) { course in
                Section(course.code) {
                    if course.sections.contains(where: { $0.kind == .discussion }) {
                        Picker("Discussion section", selection: choiceBinding(course)) {
                            ForEach(SectionChoices.options(for: course.sections), id: \.self) { choice in
                                Text(SectionChoices.title(for: choice, in: course.sections)).tag(choice)
                            }
                        }
                    }
                    Picker("Colour", selection: colorBinding(course)) {
                        ForEach(CourseColor.allCases) { color in
                            Label {
                                Text(color.title)
                            } icon: {
                                Image(systemName: "circle.fill").foregroundStyle(color.color)
                            }
                            .tag(color)
                        }
                    }
                    Picker("Slide folder", selection: folderBinding(course)) {
                        Text("None").tag("")
                        ForEach(folders) { folder in
                            Text(folder.name).tag(folder.id)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520, height: 540)
        .task(id: app.googleSignedIn) { folders = await app.slideFolders() }
        .onAppear { loadLibraryFields() }
        .sheet(item: $importing) { model in
            ImportView(model: model)
        }
    }

    /// The saved repository's GitHub page.
    private var repositoryLink: URL? {
        app.librarySettings.repository.flatMap { URL(string: "https://github.com/\($0)") }
    }

    /// Fills the library fields with the saved values.
    private func loadLibraryFields() {
        libraryFolder = app.librarySettings.folderPath ?? ""
        repository = app.librarySettings.repository ?? ""
    }

    /// Checks and saves the library fields. A refused value shows its reason; a saved one is shown as stored.
    private func saveLibrary() {
        do {
            try app.saveLibrarySettings(folder: libraryFolder, repository: repository)
            libraryError = nil
            loadLibraryFields()
        } catch {
            libraryError = UserMessage.text(for: error)
        }
    }

    /// Whether a course is followed, as a toggle.
    private func followBinding(_ course: Course) -> Binding<Bool> {
        Binding(
            get: { course.isFollowed },
            set: { value in Task { await app.setFollowed(value, course: course) } }
        )
    }

    /// A course's colour.
    private func colorBinding(_ course: Course) -> Binding<CourseColor> {
        Binding(
            get: { app.courseColors[course.id] ?? CourseColor.allCases[0] },
            set: { app.setCourseColor($0, courseID: course.id) }
        )
    }

    /// A course's discussion choice.
    private func choiceBinding(_ course: Course) -> Binding<DiscussionChoice> {
        Binding(
            get: { course.discussionChoice },
            set: { choice in Task { await app.setDiscussionChoice(choice, course: course) } }
        )
    }

    /// A course's slide folder id; an empty string means none.
    private func folderBinding(_ course: Course) -> Binding<String> {
        Binding(
            get: { course.slideFolderID ?? "" },
            set: { id in Task { await app.setSlideFolder(id.isEmpty ? nil : id, course: course) } }
        )
    }
}
