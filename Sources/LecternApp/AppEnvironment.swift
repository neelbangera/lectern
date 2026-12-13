import Foundation
import LecternLeccap
import LecternQuiz
import LecternWorker

/// The database file and sign-in services for this run. A normal run uses the real library folder; a development run swaps in stubs.
@MainActor
struct AppEnvironment {
    /// SQLite file the library is kept in.
    let databasePath: String
    /// The database of a development run, which the banner names. Nil for a normal run.
    let developmentDatabasePath: String?
    /// The UMich session.
    let umich: any UMichSession
    /// The Google sign-in for slide folders.
    let google: any GoogleDriveSession
    /// Source of courses and recordings for onboarding.
    let catalog: any LectureCatalog
    /// Where the app hears about publishing.
    let publishing: any PublishEventSource
    /// Where the app hears about sign-ins expiring and jobs failing.
    let services: any ServiceEventSource
    /// The background jobs: discovery, transcripts, slides, and publishing.
    let background: any BackgroundWork
    /// Whether a command-line tool is installed, for the launch check. Tests pass a fake, so they never touch the Mac's tools.
    let toolLookup: ToolCheck.Lookup
    /// The lecture quiz: saved questions, writing, grading, and the outcome log.
    let quizzes: any QuizProviding
    /// Checks GitHub Releases for newer versions and installs verified updates.
    let updater: any UpdateChecking

    /// Lectern's folder in Application Support, where the real library lives.
    static var supportFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "Lectern", directoryHint: .isDirectory)
    }

    /// Where lecture quizzes and their outcome log are kept.
    static var quizFolder: URL {
        supportFolder.appending(path: "quizzes", directoryHint: .isDirectory)
    }

    /// The real environment: the library in Application Support, the real UMich and Google sessions, and the background jobs on them.
    static var live: AppEnvironment {
        let umich = UMichWebSession()
        let google = GoogleWebSession()
        let background = LiveBackgroundWork(fetcher: umich.fetcher, drive: google.drive, support: supportFolder)
        return AppEnvironment(
            databasePath: supportFolder.appending(path: "lectern.sqlite").path,
            developmentDatabasePath: nil,
            umich: umich,
            google: google,
            catalog: LiveLectureCatalog(fetcher: umich.fetcher),
            publishing: PipelinePublishEvents(pipeline: background.events),
            services: PipelineServiceEvents(pipeline: background.events),
            background: background,
            toolLookup: ToolCheck.systemLookup(),
            quizzes: QuizService.live(folder: quizFolder, defaults: .standard),
            updater: GitHubAppUpdater()
        )
    }

    /// This run's environment: a development run when `LECTERN_DEV_HOME` is set in a debug build, otherwise the live one.
    static func current() -> AppEnvironment {
        #if DEBUG
        if let home = DevelopmentMode.homeFromEnvironment() {
            return DevelopmentMode.environment(home: home)
        }
        #endif
        let environment = live
        #if DEBUG
        DevelopmentDriveCheck.startIfRequested(session: environment.google)
        #endif
        return environment
    }
}
