import LecternCore
import LecternLibrary
import Observation

/// App-wide state: the screen the window shows, the courses in the database, and the sign-in services.
@MainActor
@Observable
final class AppModel {
    /// The screen the main window shows.
    enum Phase: Equatable {
        case loading
        /// No course is followed yet, so the owner goes through onboarding.
        case onboarding
        case library
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    /// Every course in the database, followed or not, sorted by code.
    private(set) var courses: [Course] = []
    private(set) var umichSignedIn: Bool
    private(set) var googleSignedIn: Bool
    /// The message from the last failed action, until the owner dismisses it.
    private(set) var failure: String?
    /// The onboarding wizard, while onboarding is showing.
    private(set) var onboarding: OnboardingModel?

    let environment: AppEnvironment
    let library: LibraryModel
    private let store: LibraryStore

    init(environment: AppEnvironment) {
        let store = LibraryStore(path: environment.databasePath)
        self.environment = environment
        self.store = store
        library = LibraryModel(store: store)
        umichSignedIn = environment.umich.isSignedIn
        googleSignedIn = environment.google.isSignedIn
    }

    /// Banners for the current state, most urgent first.
    var banners: [AppBanner] {
        AppBanner.current(
            developmentPath: environment.developmentDatabasePath,
            failure: failure,
            courses: courses,
            umichSignedIn: umichSignedIn,
            googleSignedIn: googleSignedIn
        )
    }

    /// Opens the library and picks the first screen: onboarding until a course is followed, then the library.
    func start() async {
        guard phase == .loading else { return }
        do {
            try await reloadCourses()
            if courses.contains(where: \.isFollowed) {
                phase = .library
            } else {
                showOnboarding()
            }
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Saves what onboarding chose and opens the library.
    func finishOnboarding(_ choices: OnboardingChoices) async throws {
        try await store.saveOnboarding(choices)
        try await reloadCourses()
        onboarding = nil
        phase = .library
    }

    /// Clears the failure banner.
    func dismissFailure() {
        failure = nil
    }

    /// Signs in to UMich from Settings.
    func signInUMich() async {
        await attempt { try await self.environment.umich.signIn() }
        umichSignedIn = environment.umich.isSignedIn
    }

    /// Signs out of UMich.
    func signOutUMich() {
        environment.umich.signOut()
        umichSignedIn = environment.umich.isSignedIn
    }

    /// Signs in to Google from Settings.
    func signInGoogle() async {
        await attempt { try await self.environment.google.signIn() }
        googleSignedIn = environment.google.isSignedIn
    }

    /// Signs out of Google.
    func signOutGoogle() {
        environment.google.signOut()
        googleSignedIn = environment.google.isSignedIn
    }

    /// Folders the owner can choose a slide folder from; empty when Google isn't signed in.
    func slideFolders() async -> [SlideFolder] {
        guard googleSignedIn else { return [] }
        do {
            return try await environment.google.folders()
        } catch {
            failure = error.localizedDescription
            return []
        }
    }

    /// Follows or unfollows a course. The last followed course stays followed, or onboarding would show again.
    func setFollowed(_ followed: Bool, course: Course) async {
        guard followed || courses.filter(\.isFollowed).count > 1 else {
            failure = "Keep at least one course followed. The library needs one."
            return
        }
        await attempt {
            try await self.store.setFollowed(followed, course: course)
            try await self.reloadCourses()
        }
    }

    /// Sets which discussion sections a course keeps.
    func setDiscussionChoice(_ choice: DiscussionChoice, course: Course) async {
        await saveSettings(CourseSettings(discussionChoice: choice, slideFolderID: course.slideFolderID), course: course)
    }

    /// Sets a course's slide folder, or clears it with nil.
    func setSlideFolder(_ folderID: String?, course: Course) async {
        await saveSettings(CourseSettings(discussionChoice: course.discussionChoice, slideFolderID: folderID), course: course)
    }

    /// Reads the saved courses again.
    private func reloadCourses() async throws {
        courses = try await store.courses()
    }

    /// Starts onboarding with the sign-in services for this run.
    private func showOnboarding() {
        onboarding = OnboardingModel(
            umich: environment.umich,
            google: environment.google,
            source: environment.catalog
        ) { choices in
            try await self.finishOnboarding(choices)
        }
        phase = .onboarding
    }

    /// Saves a course's settings and reads the courses again.
    private func saveSettings(_ settings: CourseSettings, course: Course) async {
        await attempt {
            try await self.store.setCourseSettings(settings, courseID: course.id)
            try await self.reloadCourses()
        }
    }

    /// Runs an action, recording its error as the failure banner. A success clears the old failure.
    private func attempt(_ action: () async throws -> Void) async {
        do {
            try await action()
            failure = nil
        } catch {
            failure = error.localizedDescription
        }
    }
}
