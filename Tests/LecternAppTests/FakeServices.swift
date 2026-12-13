import Foundation
@testable import LecternApp

/// Publish outcomes that a test scripts. The stream delivers them in order, then ends.
struct FakePublishEvents: PublishEventSource {
    let scripted: [PublishEvent]

    func events() -> AsyncStream<PublishEvent> {
        AsyncStream { continuation in
            for event in scripted {
                continuation.yield(event)
            }
            continuation.finish()
        }
    }
}

/// Service events that a test scripts. The stream delivers them in order, then ends.
struct FakeServiceEvents: ServiceEventSource {
    let scripted: [ServiceEvent]

    func events() -> AsyncStream<ServiceEvent> {
        AsyncStream { continuation in
            for event in scripted {
                continuation.yield(event)
            }
            continuation.finish()
        }
    }
}

/// A UMich session that a test starts signed in or out. It makes no network calls.
@MainActor
final class FakeUMichSession: UMichSession {
    private(set) var isSignedIn: Bool
    /// Whether waiting for a browser sign-in renews the session straight away.
    private let browserSignsIn: Bool

    init(signedIn: Bool, browserSignsIn: Bool = false) {
        isSignedIn = signedIn
        self.browserSignsIn = browserSignsIn
    }

    func renewWhenBrowserSignsIn() async -> Bool {
        browserSignsIn
    }

    func signIn() async throws {
        isSignedIn = true
    }

    func signOut() {
        isSignedIn = false
    }
}

/// A Google sign-in that a test starts signed in or out. It lists no folders and makes no network calls.
@MainActor
final class FakeGoogleDriveSession: GoogleDriveSession {
    private(set) var isSignedIn: Bool

    init(signedIn: Bool) {
        isSignedIn = signedIn
    }

    func signIn() async throws {
        isSignedIn = true
    }

    func signOut() {
        isSignedIn = false
    }

    func folders() async throws -> [SlideFolder] {
        guard isSignedIn else { throw ServiceError.signedOut("Google Drive") }
        return []
    }
}

/// A publish error with no text.
struct FakePublishError: Error {}

/// A publish error whose text carries a URL and a token. Tests check that neither reaches a banner.
struct LeakyPublishError: LocalizedError {
    var errorDescription: String? {
        "The upload to https://example.invalid/upload?token=fake-token failed."
    }
}

/// A model with fake services that never sign in or touch the network, the scripted publish and service events, and a throwaway defaults suite. Call `remove()` on the defaults in a `defer`. Every tool is found unless `installedTools` says otherwise, so the Mac's tools are never looked up. The background work is `NoBackgroundWork` unless a test passes its own.
@MainActor
func makeTestModel(
    publishing: [PublishEvent] = [],
    services: [ServiceEvent] = [],
    umichSignedIn: Bool = false,
    umichBrowserSignsIn: Bool = false,
    googleSignedIn: Bool = false,
    installedTools: @escaping @Sendable (String) -> Bool = { _ in true },
    databasePath: String? = nil,
    background: any BackgroundWork = NoBackgroundWork(),
    quizzes: any QuizProviding = FakeQuizzes(),
    updater: any UpdateChecking = NoUpdateChecker(),
    hasLegacyImportSource: Bool = false
) -> (model: AppModel, defaults: ThrowawayDefaults) {
    let defaults = ThrowawayDefaults()
    let environment = AppEnvironment(
        databasePath: databasePath ?? NSTemporaryDirectory() + "lectern-tests-\(UUID().uuidString).sqlite",
        developmentDatabasePath: nil,
        umich: FakeUMichSession(signedIn: umichSignedIn, browserSignsIn: umichBrowserSignsIn),
        google: FakeGoogleDriveSession(signedIn: googleSignedIn),
        catalog: UnavailableLectureCatalog(),
        publishing: FakePublishEvents(scripted: publishing),
        services: FakeServiceEvents(scripted: services),
        background: background,
        toolLookup: installedTools,
        quizzes: quizzes,
        updater: updater
    )
    let model = AppModel(environment: environment, defaults: defaults.defaults, hasLegacyImportSource: hasLegacyImportSource)
    return (model, defaults)
}
