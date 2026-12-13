import Foundation
import LecternCore
import LecternLibrary
import LecternPlayer
import LecternQuiz
import LecternWorker
import Observation
import SwiftUI

/// What the player window shows for one recording.
struct PlayerContent: Sendable {
    /// The recording's course, whose colour tints the player.
    let courseID: Int
    /// The standard name or the owner's rename, such as `DEMO 301 · Lecture 05 · Joins`.
    let name: String
    /// Standard name and transcript state, such as `DEMO 301 · Lecture 05 · Joins · final transcript`.
    let title: String
    let info: PlaybackInfo
    let transcript: [TranscriptSegment]
    /// The recording's transcript state, which labels the transcript in the player.
    let transcriptState: TranscriptState
    /// The course's layout and the recording's position, saved in the app's defaults.
    let memory: PlayerMemory
}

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
    private(set) var googleConfigured: Bool
    /// The message from the last failed action, until the owner dismisses it.
    private(set) var failure: String?
    /// Whether the last publish failed. The next successful publish clears it.
    private(set) var publishFailed = false
    /// Whether a background job failed on every try. The owner dismisses the banner.
    private(set) var jobFailed = false
    /// Sign-ins that stopped working while the app was running, until the owner signs in to that service again or out of it.
    private(set) var expiredSignIns: Set<SignInService> = []
    /// Waits for the owner to sign in to UMich in a browser while the UMich sign-in has expired.
    private var umichBrowserWatch: Task<Void, Never>?
    /// Each course's latest slide review that still needs the owner, by course id. A clean sync removes the course's review.
    private(set) var slideReviews: [Int: SlideReview] = [:]
    /// Required command-line tools that weren't found at launch. Optional tools are never listed.
    private(set) var missingRequiredTools: [String]
    /// A newer GitHub release found for Lectern, until dismissed or installed.
    private(set) var availableUpdate: AvailableRelease?
    /// Whether an update check is currently running.
    private(set) var isCheckingForUpdates = false
    /// Whether a verified update is currently downloading and staging.
    private(set) var isInstallingUpdate = false
    /// Feedback shown in Settings after a manual update check or update error.
    private(set) var updateStatusMessage: String?
    /// The onboarding wizard, while onboarding is showing.
    private(set) var onboarding: OnboardingModel?
    /// The discussion sections the owner has been offered, per course. A discussion section missing from this record is new.
    private(set) var offered: OfferedSections
    /// The library folder and GitHub repository from Settings.
    private(set) var librarySettings: LibrarySettings
    /// Whether the owner imported `lecture-transcripts` or chose to skip it. Publishing waits for this, because the import refuses to write over files.
    private(set) var importSettled: Bool

    let environment: AppEnvironment
    let library: LibraryModel
    private let store: LibraryStore
    /// Each course's colour, by course id. A followed course without a saved colour gets one when the courses load.
    private(set) var courseColors: [Int: CourseColor]
    /// Where the offered record is saved.
    private let defaults: UserDefaults

    init(
        environment: AppEnvironment,
        defaults: UserDefaults = .standard,
        hasLegacyImportSource: Bool = FileManager.default.fileExists(atPath: ImportModel.legacyRoot.path)
    ) {
        let store = LibraryStore(path: environment.databasePath)
        self.environment = environment
        self.store = store
        self.defaults = defaults
        offered = OfferedSections(defaults: defaults)
        librarySettings = LibrarySettings(defaults: defaults)
        importSettled = defaults.bool(forKey: Self.importSettledKey) || !hasLegacyImportSource
        courseColors = CourseColor.load(from: defaults)
        library = LibraryModel(store: store, defaults: defaults)
        umichSignedIn = environment.umich.isSignedIn
        googleSignedIn = environment.google.isSignedIn
        googleConfigured = environment.google.isConfigured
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
            expiredSignIns: expiredSignIns,
            slideReviews: Array(slideReviews.values),
            availableUpdate: availableUpdate
        )
    }

    /// The UserDefaults key for `importSettled`.
    static let importSettledKey = "libraryImportSettled"

    /// The checkout to publish to: the library folder once the import is settled, otherwise nil.
    var publishingCheckout: URL? {
        guard importSettled, let path = librarySettings.folderPath else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    /// The courses the owner follows, in code order.
    var followedCourses: [Course] {
        courses.filter(\.isFollowed)
    }

    /// The one launch of the library, which every caller of `start` waits on.
    private var startup: Task<Void, Never>?

    /// Opens the library and picks the first screen: onboarding until a course is followed, then the library. Runs once; later calls wait for that run, so the player window macOS restores at launch can wait for the background work too.
    func start() async {
        if startup == nil {
            startup = Task { await open() }
        }
        await startup?.value
    }

    private func open() async {
        guard phase == .loading else { return }
        VideoCache.shared.removeUnfinishedDownloads()
        // Publish outcomes and background events are watched for the rest of the run, not only while the first screen loads.
        Task { await watchPublishing() }
        Task { await watchServices() }
        Task { await watchLibraryUpdates() }
        if GitHubAppUpdater.automaticChecksEnabled(defaults) {
            Task { await checkForUpdates(userInitiated: false) }
        }
        do {
            try await reloadCourses()
            await environment.background.start(
                database: try await store.openDatabase(),
                signedIn: signedInServices,
                library: publishingCheckout
            )
            if courses.contains(where: \.isFollowed) {
                phase = .library
            } else {
                showOnboarding()
            }
        } catch {
            phase = .failed(UserMessage.text(for: error))
        }
    }

    /// Saves what onboarding chose and opens the library.
    func finishOnboarding(_ choices: OnboardingChoices) async throws {
        try await store.saveOnboarding(choices)
        try await reloadCourses()
        onboarding = nil
        phase = .library
        // Onboarding signs in through the sessions directly, so the background work hears about it here.
        umichSignedIn = environment.umich.isSignedIn
        googleSignedIn = environment.google.isSignedIn
        environment.background.setSignedIn(umichSignedIn, service: .umich)
        environment.background.setSignedIn(googleSignedIn, service: .google)
        environment.background.coursesChanged()
    }

    /// The sign-ins held now.
    private var signedInServices: Set<SignInService> {
        var services: Set<SignInService> = []
        if umichSignedIn { services.insert(.umich) }
        if googleSignedIn { services.insert(.google) }
        return services
    }

    /// Reads the courses and the shown course's recordings again whenever the background work changes them, until the source ends. Each update posts a notice for recordings that arrived or got a final transcript since the snapshot before it. The snapshot taken at launch is the baseline, so the launch sync's new recordings are reported and nothing before launch is.
    func watchLibraryUpdates() async {
        let updates = environment.background.updates()
        try? await reloadCourses()
        var previous = try? await AppNotifications.rows(courses: courses, store: store, shown: false)
        for await _ in updates {
            try? await reloadCourses()
            await library.refresh()
            if let shown = try? await AppNotifications.rows(courses: followedCourses, store: store, shown: true) {
                await AppNotifications.post(
                    AppNotifications.arrivals(before: previous, after: shown),
                    defaults: defaults
                )
            }
            previous = (try? await AppNotifications.rows(courses: courses, store: store, shown: false)) ?? previous
        }
    }

    /// The saved transcript for a recording whose final transcript has arrived. Nil while the recording still has its temporary transcript or none.
    func finalTranscript(recordingID: Int) async throws -> [TranscriptSegment]? {
        guard let recording = try await store.recording(id: recordingID), recording.transcriptState == .final else {
            return nil
        }
        return try await store.transcript(recordingID: recordingID)
    }

    /// What the player window shows for a recording: its standard name with the transcript's state, its playback info, its transcript, and what the player remembers for it. Without a saved transcript, Leccap's captions show as they are.
    func playerContent(recordingID: Int) async throws -> PlayerContent {
        // A player window restored at launch can ask before the library has opened, or without the library window at all.
        await start()
        guard let recording = try await store.recording(id: recordingID) else {
            throw ServiceError.notBuilt("This recording")
        }
        var name = recording.renameOverride ?? recording.rawTitle
        if let course = courses.first(where: { $0.id == recording.courseID }) {
            let rows = LibraryListing.rows(
                course: course,
                recordings: try await store.recordings(courseID: course.id),
                showAllSections: true,
                showHidden: true,
                deckTopics: try await store.deckTopics(course: course)
            )
            name = rows.first { $0.id == recordingID }?.displayName ?? name
        }
        let info = try await environment.background.playbackInfo(recordingID: recordingID)
        let saved = try await store.transcript(recordingID: recordingID)
        let transcript = saved ?? info.captions.map {
            TranscriptSegment(start: $0.start, end: $0.end, text: $0.text, source: .leccap)
        }
        let label = switch (recording.transcriptState, saved == nil, transcript.isEmpty) {
        case (.final, false, _): "final transcript"
        case (.temporary, false, _): "temporary transcript"
        case (_, _, true): "no transcript yet"
        default: "Leccap captions, not cleaned yet"
        }
        let memory = PlayerMemory(defaults: defaults, courseID: recording.courseID, recordingID: recordingID)
        return PlayerContent(
            courseID: recording.courseID, name: name,
            title: "\(name) · \(label)", info: info, transcript: transcript,
            transcriptState: recording.transcriptState, memory: memory
        )
    }

    /// Attaches the lecture quiz to a player opened on a real recording, when Pause for questions is on. A saved quiz for this transcript attaches at once; otherwise the question model writes one while the controls say "Writing questions…". A failure leaves "Questions unavailable: <reason>". Cancelling the calling task (the window's recording changed or it closed) stops the write and attaches nothing.
    func attachQuiz(to player: PlayerModel, recordingID: Int, content: PlayerContent) async {
        guard QuizSettings.isEnabled(defaults) else { return }
        let quizzes = environment.quizzes
        do {
            var quiz = await quizzes.cachedQuiz(recordingID: recordingID, transcript: content.transcript)
            if quiz == nil {
                guard QuizService.isLongEnough(content.transcript) else {
                    player.quizStatus = content.transcript.isEmpty
                        ? "No questions: this recording has no transcript yet."
                        : "No questions: this recording is too short."
                    return
                }
                player.quizStatus = "Writing questions…"
                let slideText = await lectureSlideText(recordingID: recordingID, courseID: content.courseID)
                let kind = (try? await store.recording(id: recordingID))?.kind ?? .lecture
                guard !Task.isCancelled else { return }
                quiz = try await quizzes.quiz(for: QuizRequest(
                    recordingID: recordingID,
                    title: content.name,
                    transcript: content.transcript,
                    slideTimes: content.info.slideTimes,
                    slideText: slideText,
                    kind: kind
                ))
            }
            guard !Task.isCancelled else { return }
            guard let quiz else {
                player.quizStatus = nil
                return
            }
            let finished = await quizzes.finishedCheckpoints(in: quiz)
            guard !Task.isCancelled else { return }
            player.attachQuiz(QuizSession(quiz: quiz, grader: quizzes.grader, finished: finished, isOn: true) { outcome in
                Task { await quizzes.record(outcome) }
            })
            player.quizStatus = nil
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            player.quizStatus = Self.quizUnavailable(error)
        }
    }

    /// The controls' note when questions couldn't be written, with the fixed `ClaudeError` text.
    static func quizUnavailable(_ error: any Error) -> String {
        "Questions unavailable: \(UserMessage.text(for: error))"
    }

    /// The text of the slide deck that goes with a lecture, by the rule publishing uses. Nil for a discussion, without a deck, or when it can't be read.
    private func lectureSlideText(recordingID: Int, courseID: Int) async -> String? {
        guard let course = courses.first(where: { $0.id == courseID }) else { return nil }
        return try? await store.lectureSlideText(recordingID: recordingID, course: course)
    }

    /// The recording the player offers after one: the oldest in-progress or unwatched recording of its course that the library shows by default. Nil when none is left.
    func nextRecording(after recordingID: Int) async throws -> PlayerUpNext? {
        guard let current = try await store.recording(id: recordingID),
              let course = courses.first(where: { $0.id == current.courseID }) else { return nil }
        let recordings = try await store.recordings(courseID: course.id)
        let history = WatchHistory(defaults: defaults)
        let rows = LibraryListing.rows(
            course: course,
            recordings: recordings,
            showAllSections: false,
            showHidden: false,
            deckTopics: try await store.deckTopics(course: course),
            watch: { history.status(recordingID: $0.id, duration: $0.duration) }
        )
        let rowsByID = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let candidates = recordings.filter { rowsByID[$0.id] != nil && $0.id != recordingID }
        guard let next = LibraryListing.nextToWatch(in: candidates, status: { rowsByID[$0.id]?.watch ?? .unwatched }) else {
            return nil
        }
        return PlayerUpNext(id: next.id, displayName: rowsByID[next.id]?.displayName ?? next.rawTitle)
    }

    /// Checks for new recordings, captions, and slides now.
    func refresh() {
        environment.background.refresh()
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
                if service == .umich {
                    watchForBrowserSignIn()
                }
            }
        case .jobFailedRepeatedly:
            jobFailed = true
        case .slideReview(let review):
            slideReviews[review.courseID] = review.isEmpty ? nil : review
        }
    }

    /// Passes each event from the service source to `serviceReported`, until the source ends. A UMich expiry is first renewed without a window when possible, and then never reaches the owner.
    func watchServices() async {
        for await event in environment.services.events() {
            if case .sessionExpired(.umich) = event, await renewUMichWithoutWindow() {
                continue
            }
            serviceReported(event)
        }
    }

    /// Gets UMich working again without asking the owner, when that's possible, and resumes the paused work. Canvas's own session ends long before the UMich sign-in behind it, so most expiries end here.
    private func renewUMichWithoutWindow() async -> Bool {
        guard environment.umich.isSignedIn, await environment.umich.renewWithoutWindow() else { return false }
        environment.background.setSignedIn(true, service: .umich)
        return true
    }

    /// Clears the UMich expiry once the owner signs in to UMich in a browser such as Brave, so they needn't sign in again in Lectern.
    private func watchForBrowserSignIn() {
        guard umichBrowserWatch == nil else { return }
        umichBrowserWatch = Task {
            guard await environment.umich.renewWhenBrowserSignsIn(), !Task.isCancelled else { return }
            umichBrowserWatch = nil
            expiredSignIns.remove(.umich)
            environment.background.setSignedIn(true, service: .umich)
        }
    }

    /// Stops waiting for a browser sign-in.
    private func stopWatchingForBrowserSignIn() {
        umichBrowserWatch?.cancel()
        umichBrowserWatch = nil
    }

    /// Clears the job-failure banner.
    func dismissJobFailure() {
        jobFailed = false
    }

    /// The running app's version string (for example `0.1.0`).
    var currentAppVersion: String {
        environment.updater.currentVersion
    }

    /// Checks GitHub Releases for a newer version of Lectern. Silent on network errors when automatic; reports status in Settings when user-initiated.
    func checkForUpdates(userInitiated: Bool) async {
        guard !isCheckingForUpdates, !isInstallingUpdate else { return }
        isCheckingForUpdates = true
        if userInitiated {
            updateStatusMessage = nil
        }
        defer { isCheckingForUpdates = false }
        do {
            if let release = try await environment.updater.checkForUpdate() {
                availableUpdate = release
                updateStatusMessage = "Lectern \(release.version) is available."
            } else {
                availableUpdate = nil
                if userInitiated {
                    updateStatusMessage = "Lectern \(environment.updater.currentVersion) is up to date."
                }
            }
        } catch {
            if userInitiated {
                updateStatusMessage = UserMessage.text(for: error)
            }
        }
    }

    /// Downloads, verifies, and installs `availableUpdate`, then relaunches Lectern.
    func installAvailableUpdate() async {
        guard let release = availableUpdate, !isInstallingUpdate else { return }
        isInstallingUpdate = true
        updateStatusMessage = "Downloading Lectern \(release.version)…"
        defer { isInstallingUpdate = false }
        do {
            try await environment.updater.install(release)
        } catch {
            let message = UserMessage.text(for: error)
            updateStatusMessage = message
            failure = message
        }
    }

    /// Hides the update-available banner for this session.
    func dismissAvailableUpdate() {
        availableUpdate = nil
    }

    /// Signs in to UMich from Settings.
    func signInUMich() async {
        let signedIn = await attempt { try await self.environment.umich.signIn() }
        umichSignedIn = environment.umich.isSignedIn
        if signedIn {
            stopWatchingForBrowserSignIn()
            expiredSignIns.remove(.umich)
        }
        environment.background.setSignedIn(umichSignedIn, service: .umich)
    }

    /// Signs out of UMich.
    func signOutUMich() {
        stopWatchingForBrowserSignIn()
        environment.umich.signOut()
        umichSignedIn = environment.umich.isSignedIn
        expiredSignIns.remove(.umich)
        environment.background.setSignedIn(false, service: .umich)
    }

    /// Signs in to Google from Settings.
    func signInGoogle() async {
        let signedIn = await attempt { try await self.environment.google.signIn() }
        googleSignedIn = environment.google.isSignedIn
        if signedIn {
            expiredSignIns.remove(.google)
        }
        environment.background.setSignedIn(googleSignedIn, service: .google)
    }

    /// Signs out of Google.
    func signOutGoogle() {
        environment.google.signOut()
        googleSignedIn = environment.google.isSignedIn
        expiredSignIns.remove(.google)
        environment.background.setSignedIn(false, service: .google)
    }

    /// The currently configured Google OAuth client ID, if any.
    var googleClientID: String? {
        environment.google.configuredClientID
    }

    /// Saves a Google OAuth client ID to Application Support (outside git) and updates the live Google session without restarting.
    func saveGoogleClientID(_ raw: String) async throws {
        try await environment.google.setClientID(raw)
        googleConfigured = environment.google.isConfigured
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
            failure = UserMessage.text(for: error)
            return []
        }
    }

    /// Follows or unfollows a course. The last followed course stays followed, or onboarding would show again.
    func setFollowed(_ followed: Bool, course: Course) async {
        guard followed || courses.filter(\.isFollowed).count > 1 else {
            failure = "Keep at least one course followed. The library needs one."
            return
        }
        let saved = await attempt {
            try await self.store.setFollowed(followed, course: course)
            try await self.reloadCourses()
        }
        if saved {
            environment.background.coursesChanged()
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
            environment.background.coursesChanged()
        }
    }

    /// Sets a course's slide folder, or clears it with nil.
    func setSlideFolder(_ folderID: String?, course: Course) async {
        if await saveSettings(CourseSettings(discussionChoice: course.discussionChoice, slideFolderID: folderID), course: course) {
            environment.background.coursesChanged()
        }
    }

    /// Checks and saves the library folder and GitHub repository from Settings. When either value is refused, nothing is saved, and the error says why.
    func saveLibrarySettings(folder: String, repository: String) throws {
        let settings = try LibrarySettings.validated(folder: folder, repository: repository)
        settings.save(to: defaults)
        librarySettings = settings
        environment.background.setLibrary(publishingCheckout)
    }

    /// Records that the import ran or was skipped, which lets publishing start.
    func settleImport() {
        importSettled = true
        defaults.set(true, forKey: Self.importSettledKey)
        environment.background.setLibrary(publishingCheckout)
    }

    /// Every saved recording of the followed courses, for the import's discussion matching.
    func followedRecordings() async throws -> [Recording] {
        try await store.recordings(courseIDs: followedCourses.map(\.id))
    }

    /// Reads the saved courses again, then starts the offered record for followed courses that have none.
    private func reloadCourses() async throws {
        courses = try await store.courses()
        seedOffered()
        assignCourseColors()
    }

    /// Gives each followed course without a colour the first unused one, and saves only when something changed.
    private func assignCourseColors() {
        let colors = CourseColor.assigned(saved: courseColors, courseIDs: followedCourses.map(\.id))
        guard colors != courseColors else { return }
        courseColors = colors
        CourseColor.save(colors, to: defaults)
    }

    /// A course's colour. A course that hasn't been given one yet shows the first colour.
    func courseColor(_ courseID: Int) -> Color {
        (courseColors[courseID] ?? CourseColor.allCases[0]).color
    }

    /// Saves the colour the owner chose for a course.
    func setCourseColor(_ color: CourseColor, courseID: Int) {
        courseColors[courseID] = color
        CourseColor.save(courseColors, to: defaults)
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
            failure = UserMessage.text(for: error)
            return false
        }
    }
}
