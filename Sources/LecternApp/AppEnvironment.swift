import Foundation
import LecternLeccap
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
    /// Where the app hears about publishing. The live app has no publisher yet, so it hears nothing.
    let publishing: any PublishEventSource
    /// Where the app hears about sign-ins expiring and jobs failing. The live app has no source yet, so it hears nothing.
    let services: any ServiceEventSource
    /// Whether a command-line tool is installed, for the launch check. Tests pass a fake, so they never touch the Mac's tools.
    let toolLookup: ToolCheck.Lookup

    /// Lectern's folder in Application Support, where the real library lives.
    static var supportFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "Lectern", directoryHint: .isDirectory)
    }

    /// The real environment: the library in Application Support, and the real UMich and Google sessions.
    static var live: AppEnvironment {
        AppEnvironment(
            databasePath: supportFolder.appending(path: "lectern.sqlite").path,
            developmentDatabasePath: nil,
            umich: UMichWebSession(),
            google: GoogleWebSession(),
            catalog: UnavailableLectureCatalog(),
            publishing: UnavailablePublishEvents(),
            services: UnavailableServiceEvents(),
            toolLookup: ToolCheck.systemLookup()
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
