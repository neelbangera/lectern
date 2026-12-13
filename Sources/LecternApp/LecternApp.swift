import SwiftUI

/// Lectern's windows: the main window (onboarding, then the library), one player window that plays whichever recording was opened last, and Settings.
@main
struct LecternApp: App {
    @State private var app = AppModel(environment: AppEnvironment.current())
    @State private var playerWindow = PlayerWindowState()

    var body: some Scene {
        WindowGroup("Lectern", id: "main") {
            RootView()
                .environment(app)
                .textSelection(.enabled)
                #if DEBUG
                .task { await DevelopmentSessionCheck.runIfRequested(session: app.environment.umich) }
                .modifier(DevelopmentPlayerLaunch())
                #endif
                // After the Dev modifier, which reads it too.
                .environment(playerWindow)
        }
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    Task { await app.checkForUpdates(userInitiated: true) }
                }
                .disabled(app.isCheckingForUpdates || app.isInstallingUpdate)
            }
        }
        #if DEBUG
        .commands { DevelopmentCommands(app: app, playerWindow: playerWindow) }
        #endif
        // One player window: opening a recording replaces what it shows, so a value-based WindowGroup (one window per value) doesn't fit.
        Window("Player", id: "player") {
            PlayerPlaceholderView()
                .environment(app)
                .environment(playerWindow)
                .textSelection(.enabled)
                // A `Window` scene can't go full screen unless asked. There, the toolbar slides down only when the pointer reaches the top.
                .windowFullScreenBehavior(.enabled)
                .windowToolbarFullScreenVisibility(.onHover)
        }
        .defaultSize(width: 1280, height: 760)
        .commands { PlaybackCommands() }
        Settings {
            SettingsView()
                .environment(app)
                .textSelection(.enabled)
        }
    }
}
