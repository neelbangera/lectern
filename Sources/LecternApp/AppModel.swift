import Foundation
import LecternCore
import LecternLibrary
import LecternWorker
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
    /// Whether the last publish failed. The next successful publish clears it.
    private(set) var publishFailed = false
    /// Whether a background job failed on every try. The owner dismisses the banner.
    private(set) var jobFailed = false
    /// Sign-ins that stopped working while the app was running, until the owner signs in to that service again or out of it.
    private(set) var expiredSignIns: Set<SignInService> = []
    /// Required command-line tools that weren't found at launch. Optional tools are never listed.
    private(set) var missingRequiredTools: [String]
    /// The onboarding wizard, while onboarding is showing.
    private(set) var onboarding: OnboardingModel?
    /// The discussion sections the owner has been offered, per course. A discussion section missing from this record is new.
    private(set) var offered: OfferedSections
    /// The library folder and GitHub repository from Settings.
    private(set) var librarySettings: LibrarySettings

    let environment: AppEnvironment
    let library: LibraryModel
    private let store: LibraryStore
    /// Where the offered record is saved.
    private let defaults: UserDefaults

    init(environment: AppEnvironment, defaults: UserDefaults = .standard) {
        let store = LibraryStore(path: environment.databasePath)
        self.environment = environment
        self.store = store
        self.defaults = defaults
        offered = OfferedSections(defaults: defaults)
        librarySettings = LibrarySettings(defaults: defaults)
        library = LibraryModel(store: store)
        umichSignedIn = environment.umich.isSignedIn
        googleSignedIn = environment.google.isSignedIn
        // The launch check runs once here, with the lookup this run was given.
        missingRequiredTools = ToolCheck(lookup: environment.toolLookup).check().missingRequired
    }

    /// Banners for the current state, most urgent first.
    var banners: [AppBanner] {
        AppBanner.current(
            developmentPath: environment.developmentDatabasePath,
            failure: failure,
            publishFailed: publishFailed,
            courses: courses,
            offered: offered,
            umichSignedIn: umichSignedIn,
            googleSignedIn: googleSignedIn,
            missingRequiredTools: missingRequiredTools,
            jobFailed: jobFailed,
            expiredSignIns: expiredSignIns
        )
    }

    /// The courses the owner follows, in code order.
    var followedCourses: [Course] {
        courses.filter(\.isFollowed)
    }

    /// Opens the library and picks the first screen: onboarding until a course is followed, then the library.
    func start() async {
        guard phase == .loading else { return }
        // Publish outcomes and background events are watched for the rest of the run, not only while the first screen loads.
        Task { await watchPublishing() }
        Task { await watchServices() }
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

    /// Clears a course's new-section banner by recording its discussion sections as offered.
    func dismissNewSections(courseID: Int) {
        guard let course = courses.first(where: { $0.id == courseID }) else { return }
        recordOffered(course)
    }

    /// Records one publish outcome. A failure sets the publish banner, and a success clears it. The error itself is not kept, so its text never reaches the screen.
    func publishReported(_ event: PublishEvent) {
        switch event {
        case .succeeded:
            publishFailed = false
        case .failed:
            publishFailed = true
        }
    }

    /// Passes each outcome from the publish source to `publishReported`, until the source ends.
    func watchPublishing() async {
        for await event in environment.publishing.events() {
            publishReported(event)
        }
    }

    /// Records one background event. An expired session counts only while the app still thinks it is signed in. A session it already thinks is signed out is left to the sign-in banner, which shows when courses need that sign-in.
    func serviceReported(_ event: ServiceEvent) {
        switch event {
        case .sessionExpired(let service):
            if isSignedIn(service) {
                expiredSignIns.insert(service)
            }
        case .jobFailedRepeatedly:
            jobFailed = true
        }
    }

    /// Passes each event from the service source to `serviceReported`, until the source ends.
    func watchServices() async {
        for await event in environment.services.events() {
            serviceReported(event)
        }
    }

    /// Clears the job-failure banner.
    func dismissJobFailure() {
        jobFailed = false
    }

    /// Signs in to UMich from Settings.
    func signInUMich() async {
        let signedIn = await attempt { try await self.environment.umich.signIn() }
        umichSignedIn = environment.umich.isSignedIn
        if signedIn {
            expiredSignIns.remove(.umich)
        }
    }

    /// Signs out of UMich.
    func signOutUMich() {
        environment.umich.signOut()
        umichSignedIn = environment.umich.isSignedIn
        expiredSignIns.remove(.umich)
    }

    /// Signs in to Google from Settings.
    func signInGoogle() async {
        let signedIn = await attempt { try await self.environment.google.signIn() }
        googleSignedIn = environment.google.isSignedIn
        if signedIn {
            expiredSignIns.remove(.google)
        }
    }

    /// Signs out of Google.
    func signOutGoogle() {
        environment.google.signOut()
        googleSignedIn = environment.google.isSignedIn
        expiredSignIns.remove(.google)
    }

    /// Whether the app counts a service as signed in.
    private func isSignedIn(_ service: SignInService) -> Bool {
        switch service {
        case .umich: umichSignedIn
        case .google: googleSignedIn
        }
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

    /// Sets which discussion sections a course keeps. A saved choice counts as having seen the course's discussion sections.
    func setDiscussionChoice(_ choice: DiscussionChoice, course: Course) async {
        let saved = await saveSettings(
            CourseSettings(discussionChoice: choice, slideFolderID: course.slideFolderID),
            course: course
        )
        if saved {
            recordOffered(course)
        }
    }

    /// Sets a course's slide folder, or clears it with nil.
    func setSlideFolder(_ folderID: String?, course: Course) async {
        await saveSettings(CourseSettings(discussionChoice: course.discussionChoice, slideFolderID: folderID), course: course)
    }

    /// Checks and saves the library folder and GitHub repository from Settings. When either value is refused, nothing is saved, and the error says why.
    func saveLibrarySettings(folder: String, repository: String) throws {
        let settings = try LibrarySettings.validated(folder: folder, repository: repository)
        settings.save(to: defaults)
        librarySettings = settings
    }

    /// Reads the saved courses again, then starts the offered record for followed courses that have none.
    private func reloadCourses() async throws {
        courses = try await store.courses()
        seedOffered()
    }

    /// Records the current discussion sections of followed courses that have no offered record yet, and saves only when something changed.
    private func seedOffered() {
        var seeded = offered
        for course in courses where course.isFollowed {
            seeded.seed(discussionNumbers(of: course), courseID: course.id)
        }
        guard seeded != offered else { return }
        offered = seeded
        offered.save(to: defaults)
    }

    /// Records a course's current discussion sections as offered, and saves the record.
    private func recordOffered(_ course: Course) {
        offered.record(discussionNumbers(of: course), courseID: course.id)
        offered.save(to: defaults)
    }

    /// The numbers of a course's discussion sections.
    private func discussionNumbers(of course: Course) -> [String] {
        course.sections.filter { $0.kind == .discussion }.map(\.number)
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

    /// Saves a course's settings and reads the courses again. Returns whether the save worked.
    @discardableResult
    private func saveSettings(_ settings: CourseSettings, course: Course) async -> Bool {
        await attempt {
            try await self.store.setCourseSettings(settings, courseID: course.id)
            try await self.reloadCourses()
        }
    }

    /// Runs an action, recording its error as the failure banner. A success clears the old failure. Returns whether the action worked.
    @discardableResult
    private func attempt(_ action: () async throws -> Void) async -> Bool {
        do {
            try await action()
            failure = nil
            return true
        } catch {
            failure = error.localizedDescription
            return false
        }
    }
}
