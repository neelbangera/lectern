import LecternCore
import LecternLibrary
import Observation

/// The onboarding steps in order. The section step is skipped when no followed course has a choice to make.
enum OnboardingStep: Int, CaseIterable {
    case umich, courses, sections, google, review

    /// The heading for the step.
    var title: String {
        switch self {
        case .umich: "Sign in to UMich"
        case .courses: "Choose your courses"
        case .sections: "Choose discussion sections"
        case .google: "Connect Google Drive for slides"
        case .review: "Ready to fill your library"
        }
    }

    /// The step after this one, or nil on the last step.
    func next(sectionsNeeded: Bool) -> OnboardingStep? {
        guard let following = OnboardingStep(rawValue: rawValue + 1) else { return nil }
        return following == .sections && !sectionsNeeded ? .google : following
    }

    /// The step before this one, or nil on the first step.
    func previous(sectionsNeeded: Bool) -> OnboardingStep? {
        guard let before = OnboardingStep(rawValue: rawValue - 1) else { return nil }
        return before == .sections && !sectionsNeeded ? .courses : before
    }
}

/// What the owner chose during onboarding, ready to save.
struct OnboardingChoices: Sendable {
    /// Every course found, with its recordings. Courses that aren't followed are saved too, so Settings can follow them later.
    var catalog: [CatalogCourse]
    /// Ids of the courses the owner follows.
    var followedIDs: Set<Int>
    /// Settings for each followed course.
    var settings: [Int: CourseSettings]
}

/// Drives onboarding: the sign-ins, the course list, discussion sections, slide folders, then saving.
@MainActor
@Observable
final class OnboardingModel {
    private(set) var step: OnboardingStep = .umich
    /// Courses found by discovery, with their sections filled in.
    private(set) var catalog: [CatalogCourse] = []
    /// Folders the owner can choose from, once Google is signed in.
    private(set) var slideFolders: [SlideFolder] = []
    private(set) var umichSignedIn: Bool
    private(set) var googleSignedIn: Bool
    private(set) var isWorking = false
    private(set) var errorMessage: String?
    /// Ids of the courses the owner follows.
    var followedIDs: Set<Int> = []
    /// The discussion section choice per course id; a missing course keeps all sections.
    var discussionChoices: [Int: DiscussionChoice] = [:]
    /// The slide folder id per course id; a missing course has none.
    var folderIDs: [Int: String] = [:]

    private let umich: any UMichSession
    private let google: any GoogleDriveSession
    private let source: any LectureCatalog
    private let save: @MainActor (OnboardingChoices) async throws -> Void

    /// Creates the wizard. `save` receives the choices on Finish.
    init(
        umich: any UMichSession,
        google: any GoogleDriveSession,
        source: any LectureCatalog,
        save: @escaping @MainActor (OnboardingChoices) async throws -> Void
    ) {
        self.umich = umich
        self.google = google
        self.source = source
        self.save = save
        umichSignedIn = umich.isSignedIn
        googleSignedIn = google.isSignedIn
    }

    /// Catalog courses the owner follows.
    var followedCourses: [CatalogCourse] {
        catalog.filter { followedIDs.contains($0.course.id) }
    }

    /// Followed courses with more than one discussion section, so the owner must choose.
    var coursesNeedingSection: [CatalogCourse] {
        followedCourses.filter { SectionRules.needsSectionChoice($0.course.sections) }
    }

    /// Whether the section step is shown at all.
    var sectionsNeeded: Bool {
        !coursesNeedingSection.isEmpty
    }

    /// Whether a Google OAuth client ID is available for Drive sign-in.
    var googleConfigured: Bool { google.isConfigured }

    /// Whether the Continue or Finish button can be used on this step. Google Drive is optional so new installs can start watching lectures right away.
    var canContinue: Bool {
        guard !isWorking else { return false }
        switch step {
        case .umich: return umichSignedIn
        case .courses: return !followedIDs.isEmpty
        case .sections, .google, .review: return true
        }
    }

    /// Signs in to UMich.
    func signInUMich() async {
        await attempt {
            try await self.umich.signIn()
            self.umichSignedIn = self.umich.isSignedIn
        }
    }

    /// Signs in to Google, then loads the folders to choose from.
    func signInGoogle() async {
        await attempt {
            try await self.google.signIn()
            self.googleSignedIn = self.google.isSignedIn
            self.slideFolders = try await self.google.folders()
        }
    }

    /// Goes to the next step, doing this step's work first. On the last step, saves.
    func continueFromStep() async {
        guard canContinue else { return }
        if step == .review {
            await finish()
            return
        }
        if step == .umich {
            await attempt { try await self.loadCatalog() }
            guard errorMessage == nil else { return }
        }
        step = step.next(sectionsNeeded: sectionsNeeded) ?? step
    }

    /// Goes back one step, skipping the section step when it wasn't shown.
    func goBack() {
        guard !isWorking, let previous = step.previous(sectionsNeeded: sectionsNeeded) else { return }
        step = previous
    }

    /// Finds the courses and follows all of them by default.
    private func loadCatalog() async throws {
        let found = try await source.discover()
        catalog = found.map { entry in
            var course = entry
            course.course.sections = SectionRules.sections(in: entry.recordings)
            return course
        }
        followedIDs = Set(catalog.map(\.course.id))
    }

    /// Saves the choices through the app.
    private func finish() async {
        let settings = followedIDs.reduce(into: [Int: CourseSettings]()) { result, id in
            result[id] = CourseSettings(discussionChoice: discussionChoices[id] ?? .all, slideFolderID: folderIDs[id])
        }
        let choices = OnboardingChoices(catalog: catalog, followedIDs: followedIDs, settings: settings)
        await attempt { try await self.save(choices) }
    }

    /// Runs one step's work, showing progress and recording its error.
    private func attempt(_ work: () async throws -> Void) async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await work()
        } catch {
            errorMessage = UserMessage.text(for: error)
        }
    }
}
