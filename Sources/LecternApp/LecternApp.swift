import SwiftUI

/// Lectern's windows: the main window (onboarding, then the library), one player window per recording, and Settings.
@main
struct LecternApp: App {
    @State private var app = AppModel(environment: AppEnvironment.current())

    var body: some Scene {
        WindowGroup("Lectern", id: "main") {
            RootView()
                .environment(app)
                #if DEBUG
                .task { await DevelopmentSessionCheck.runIfRequested(session: app.environment.umich) }
                #endif
        }
        #if DEBUG
        .commands { DevelopmentCommands(app: app) }
        #endif
        WindowGroup("Player", id: "player", for: Int.self) { _ in
            PlayerPlaceholderView()
        }
        Settings {
            SettingsView()
                .environment(app)
        }
    }
}
