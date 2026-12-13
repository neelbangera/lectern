import LecternCore
import SwiftUI

/// The onboarding wizard: one step at a time, with Back and Continue.
struct OnboardingView: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(model.step.title).font(.title2.bold())
            stepContent
            Spacer(minLength: 0)
            if let message = model.errorMessage {
                Text(message).foregroundStyle(.red)
            }
            HStack {
                Button("Back") { model.goBack() }
                    .disabled(model.step == .umich || model.isWorking)
                Spacer()
                Button(continueTitle) {
                    Task { await model.continueFromStep() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canContinue)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The body of the current step.
    @ViewBuilder private var stepContent: some View {
        switch model.step {
        case .umich: umichStep
        case .courses: coursesStep
        case .sections: sectionsStep
        case .google: googleStep
        case .review: reviewStep
        }
    }

    private var umichStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("A UMich login window opens inside Lectern. You sign in with your UMich account and approve the Duo push. Lectern never sees or stores your password.")
                .fixedSize(horizontal: false, vertical: true)
            Button(model.umichSignedIn ? "Signed in" : "Sign in to UMich") {
                Task { await model.signInUMich() }
            }
            .disabled(model.umichSignedIn || model.isWorking)
            if model.isWorking {
                ProgressView("Finding your courses…")
            }
        }
    }

    private var coursesStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pick the courses to follow. Lectern checks Leccap for their recordings.")
            List(model.catalog, id: \.course.id) { entry in
                Toggle("\(entry.course.code) · \(entry.course.term)", isOn: followBinding(entry.course.id))
            }
        }
    }

    private var sectionsStep: some View {
        Form {
            ForEach(model.coursesNeedingSection, id: \.course.id) { entry in
                Picker(entry.course.code, selection: choiceBinding(entry.course.id)) {
                    ForEach(SectionChoices.options(for: entry.course.sections), id: \.self) { choice in
                        Text(SectionChoices.title(for: choice, in: entry.course.sections)).tag(choice)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    /// The label on the primary onboarding button.
    private var continueTitle: String {
        switch model.step {
        case .review: "Finish"
        case .google where !model.googleSignedIn: "Skip for Now"
        default: "Continue"
        }
    }

    private var googleStep: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Lectern reads each course's slide decks from one Drive folder. It never changes anything in Drive.")
                .fixedSize(horizontal: false, vertical: true)
            if model.googleSignedIn {
                Form {
                    ForEach(model.followedCourses, id: \.course.id) { entry in
                        Picker(entry.course.code, selection: folderBinding(entry.course.id)) {
                            Text("None").tag("")
                            ForEach(model.slideFolders) { folder in
                                Text(folder.name).tag(folder.id)
                            }
                        }
                    }
                }
                .formStyle(.grouped)
            } else {
                if model.googleConfigured {
                    Button("Sign in to Google") { Task { await model.signInGoogle() } }
                        .disabled(model.isWorking)
                } else {
                    Text("Google Drive slide sync is optional and uses your own Google OAuth client ID (see docs/SETUP.md). You can skip this step now and configure it later in Settings.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var reviewStep: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(model.followedCourses, id: \.course.id) { entry in
                if model.coursesNeedingSection.contains(where: { $0.course.id == entry.course.id }) {
                    let choice = model.discussionChoices[entry.course.id] ?? .all
                    Text("\(entry.course.code): \(SectionChoices.title(for: choice, in: entry.course.sections))")
                } else {
                    Text(entry.course.code)
                }
            }
            Text("Finish saves these choices and fills the library with every lecture you can see now.")
                .foregroundStyle(.secondary)
        }
    }

    /// Whether a course is followed, as a toggle.
    private func followBinding(_ courseID: Int) -> Binding<Bool> {
        Binding(
            get: { model.followedIDs.contains(courseID) },
            set: { isOn in
                if isOn {
                    model.followedIDs.insert(courseID)
                } else {
                    model.followedIDs.remove(courseID)
                }
            }
        )
    }

    /// A course's discussion choice, defaulting to all sections.
    private func choiceBinding(_ courseID: Int) -> Binding<DiscussionChoice> {
        Binding(
            get: { model.discussionChoices[courseID] ?? .all },
            set: { model.discussionChoices[courseID] = $0 }
        )
    }

    /// A course's slide folder id; an empty string means none.
    private func folderBinding(_ courseID: Int) -> Binding<String> {
        Binding(
            get: { model.folderIDs[courseID] ?? "" },
            set: { model.folderIDs[courseID] = $0.isEmpty ? nil : $0 }
        )
    }
}
