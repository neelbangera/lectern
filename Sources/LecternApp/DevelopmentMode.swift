#if DEBUG
import Foundation
import LecternWorker

/// Development runs. `LECTERN_DEV_HOME=<folder>` keeps a separate database in that folder, with stub sign-ins and sample courses.
///
/// Only debug builds include this code, so a release build never reads the variable and never sees the stubs or the sample data.
enum DevelopmentMode {
    /// The environment variable that names the development folder.
    static let homeVariable = "LECTERN_DEV_HOME"

    /// The development folder from the environment, or nil for a normal run.
    static func homeFromEnvironment() -> URL? {
        guard let path = ProcessInfo.processInfo.environment[homeVariable], !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    /// The environment for a development folder. Its database must not sit inside the real library folder.
    @MainActor
    static func environment(home: URL) -> AppEnvironment {
        let database = home.appending(path: "lectern.sqlite")
        let realFolder = AppEnvironment.supportFolder.standardizedFileURL.path + "/"
        precondition(
            !database.standardizedFileURL.path.hasPrefix(realFolder),
            "LECTERN_DEV_HOME must not point inside Application Support/Lectern"
        )
        // An existing database means this is a relaunch, so the stub sign-ins stay signed in.
        let isRelaunch = FileManager.default.fileExists(atPath: database.path)
        return AppEnvironment(
            databasePath: database.path,
            developmentDatabasePath: database.path,
            umich: StubUMichSession(signedIn: isRelaunch),
            google: StubGoogleDriveSession(signedIn: isRelaunch),
            catalog: SampleCatalog(),
            publishing: StubPublishEvents(),
            services: UnavailableServiceEvents(),
            background: NoBackgroundWork(),
            toolLookup: ToolCheck.systemLookup(),
            // Quizzes stay in the development folder. Sample courses can't play, so nothing is written there.
            quizzes: QuizService.live(folder: home.appending(path: "quizzes"), defaults: .standard),
            updater: NoUpdateChecker()
        )
    }
}
#endif
