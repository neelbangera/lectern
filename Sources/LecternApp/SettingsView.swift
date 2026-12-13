import LecternCore
import LecternQuiz
import ServiceManagement
import SwiftUI

/// Settings: the two sign-ins, login and notification switches, lecture questions, the library folder and GitHub repository, which courses are followed, and each course's colour, discussion section, and slide folder.
struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @State private var folders: [SlideFolder] = []
    @State private var libraryFolder = ""
    @State private var repository = ""
    @State private var libraryError: String?
    @State private var googleClientID = ""
    @State private var googleClientError: String?
    @State private var googleClientSaved = false
    @State private var importing: ImportModel?
    @State private var launchStatus: SMAppService.Status = .notRegistered
    @State private var launchError: String?
    @AppStorage(AppNotifications.enabledKey) private var notifyNewRecordings = true
    @AppStorage(GitHubAppUpdater.automaticCheckKey) private var checkForUpdatesAutomatically = true
    @AppStorage(QuizSettings.enabledKey) private var quizEnabled = true
    @AppStorage(QuizSettings.gradingModelKey) private var gradingModel: ClaudeModel = .defaultGrading
    @AppStorage(QuizSettings.gradingEffortKey) private var gradingEffort: ClaudeEffort = .defaultGrading
    @AppStorage(QuizSettings.writingModelKey) private var writingModel: ClaudeModel = .defaultWriting
    @AppStorage(QuizSettings.writingEffortKey) private var writingEffort: ClaudeEffort = .defaultWriting
    /// The last Claude Code check's result, or nil before one.
    @State private var claudeCheck: (ok: Bool, message: String)?
    @State private var checkingClaude = false

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open at login", isOn: launchBinding)
                if let launchNote {
                    Text(launchNote).foregroundStyle(.secondary)
                }
                if let launchError {
                    Text(launchError).foregroundStyle(.red)
                }
                Toggle("Check for updates automatically", isOn: $checkForUpdatesAutomatically)
                HStack {
                    if app.isCheckingForUpdates || app.isInstallingUpdate {
                        ProgressView().controlSize(.small)
                        Text(app.isInstallingUpdate ? "Updating…" : "Checking for updates…")
                            .foregroundStyle(.secondary)
                    } else if let status = app.updateStatusMessage {
                        Text(status).foregroundStyle(.secondary)
                    } else {
                        Text("Version \(app.currentAppVersion)").foregroundStyle(.secondary)
                    }
                    Spacer()
                    if app.availableUpdate != nil {
                        Button("Update Now") {
                            Task { await app.installAvailableUpdate() }
                        }
                        .disabled(app.isInstallingUpdate)
                    }
                    Button("Check for Updates") {
                        Task { await app.checkForUpdates(userInitiated: true) }
                    }
                    .disabled(app.isCheckingForUpdates || app.isInstallingUpdate)
                }
            }
            Section("Notifications") {
                Toggle("Notify about new recordings", isOn: $notifyNewRecordings)
            }
            Section("Lecture questions") {
                Toggle("Pause for questions", isOn: $quizEnabled)
                Picker("Grading model", selection: $gradingModel) {
                    ForEach(ClaudeModel.allCases) { model in
                        Text(model.displayName).tag(model)
                    }
                }
                Picker("Grading effort", selection: $gradingEffort) {
                    ForEach(ClaudeEffort.allCases) { effort in
                        Text(effort.displayName).tag(effort)
                    }
                }
                Picker("Question model", selection: $writingModel) {
                    ForEach(ClaudeModel.allCases) { model in
                        Text(model.displayName).tag(model)
                    }
                }
                Picker("Question effort", selection: $writingEffort) {
                    ForEach(ClaudeEffort.allCases) { effort in
                        Text(effort.displayName).tag(effort)
                    }
                }
                Text("Uses your Claude Code login. Transcript excerpts and your answers are sent to Anthropic. Questions are written once per lecture; a new grading model or effort applies to the next answer. More effort gives more careful replies but slower ones.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                HStack {
                    if checkingClaude {
                        ProgressView().controlSize(.small)
                    } else if let claudeCheck {
                        Text(claudeCheck.message).foregroundStyle(claudeCheck.ok ? Color.secondary : Color.red)
                    }
                    Spacer()
                    Button("Check Claude Code") {
                        checkingClaude = true
                        Task {
                            claudeCheck = await ClaudeCodeCheck.run()
                            checkingClaude = false
                        }
                    }
                    .disabled(checkingClaude)
                }
            }
            Section("Accounts") {
                LabeledContent("UMich") {
                    accountRow(
                        signedIn: app.umichSignedIn, expired: app.expiredSignIns.contains(.umich),
                        signIn: { await app.signInUMich() }, signOut: app.signOutUMich
                    )
                }
                LabeledContent("Google Drive") {
                    accountRow(
                        signedIn: app.googleSignedIn, expired: app.expiredSignIns.contains(.google),
                        signIn: { await app.signInGoogle() }, signOut: app.signOutGoogle
                    )
                }
                if !app.googleSignedIn {
                    if app.googleConfigured {
                        DisclosureGroup("Custom Google Client ID (optional)") {
                            googleClientIDControls
                        }
                    } else {
                        googleClientIDControls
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
        .onAppear {
            loadLibraryFields()
            googleClientID = app.googleClientID ?? ""
            launchStatus = SMAppService.mainApp.status
        }
        .sheet(item: $importing) { model in
            ImportView(model: model)
        }
    }

    /// Whether Lectern opens at login, as the system reports it.
    /// One account's state and buttons. An expired sign-in still has its saved session, so it offers Sign In beside Sign Out.
    private func accountRow(signedIn: Bool, expired: Bool, signIn: @escaping () async -> Void, signOut: @escaping () -> Void) -> some View {
        HStack {
            if expired {
                Text("Expired").foregroundStyle(.orange)
            } else {
                Text(signedIn ? "Signed in" : "Signed out").foregroundStyle(.secondary)
            }
            if expired || !signedIn {
                Button("Sign In") { Task { await signIn() } }
            }
            if signedIn {
                Button("Sign Out", action: signOut)
            }
        }
    }

    private var launchBinding: Binding<Bool> {
        Binding(
            get: { launchStatus == .enabled },
            set: { on in setLaunchAtLogin(on) }
        )
    }

    /// What to tell the owner when the system needs them to act, or nil when nothing needs saying.
    private var launchNote: String? {
        switch launchStatus {
        case .requiresApproval:
            return "Approve Lectern under System Settings, Login Items."
        case .notFound:
            return "Move Lectern to Applications to open it at login."
        default:
            return nil
        }
    }

    /// Registers or unregisters Lectern as a login item, then shows the status the system now reports.
    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchError = nil
        } catch {
            launchError = UserMessage.text(for: error)
        }
        launchStatus = SMAppService.mainApp.status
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

    /// Input and status text for configuring or overriding the Google OAuth client ID.
    @ViewBuilder
    private var googleClientIDControls: some View {
        LabeledContent("Client ID") {
            HStack {
                TextField("Google Client ID", text: $googleClientID, prompt: Text("xxxx.apps.googleusercontent.com"))
                    .labelsHidden()
                    .onSubmit { Task { await saveGoogleClientID() } }
                Button("Save") { Task { await saveGoogleClientID() } }
            }
        }
        if let googleClientError {
            Text(googleClientError).foregroundStyle(.red).font(.callout)
        } else if googleClientSaved {
            Text("Saved. You can sign in to Google Drive now.")
                .foregroundStyle(.secondary)
                .font(.callout)
        } else if app.googleConfigured {
            Text("Lectern includes a built-in client ID. Clear and save to restore the default, or enter your own (see docs/SETUP.md).")
                .foregroundStyle(.secondary)
                .font(.callout)
        } else {
            Text("Optional. Needed only for syncing course slides from Google Drive (see docs/SETUP.md).")
                .foregroundStyle(.secondary)
                .font(.callout)
        }
    }

    /// Saves the Google OAuth client ID outside the repo in Application Support.
    private func saveGoogleClientID() async {
        googleClientSaved = false
        do {
            try await app.saveGoogleClientID(googleClientID)
            googleClientError = nil
            googleClientID = app.googleClientID ?? ""
            googleClientSaved = app.googleConfigured
        } catch {
            googleClientError = "Enter a valid Google OAuth client ID ending in .apps.googleusercontent.com."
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
