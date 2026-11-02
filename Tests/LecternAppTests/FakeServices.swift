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

/// A publish error with no text.
struct FakePublishError: Error {}

/// A publish error whose text carries a URL and a token. Tests check that neither reaches a banner.
struct LeakyPublishError: LocalizedError {
    var errorDescription: String? {
        "The upload to https://example.invalid/upload?token=fake-token failed."
    }
}

/// A model with fake services that never sign in or touch the network, the scripted publish events, and a throwaway defaults suite. Call `remove()` on the defaults in a `defer`.
@MainActor
func makeTestModel(publishing: [PublishEvent] = []) -> (model: AppModel, defaults: ThrowawayDefaults) {
    let defaults = ThrowawayDefaults()
    let environment = AppEnvironment(
        databasePath: NSTemporaryDirectory() + "lectern-tests-\(UUID().uuidString).sqlite",
        developmentDatabasePath: nil,
        umich: UnavailableUMichSession(),
        google: UnavailableGoogleDriveSession(),
        catalog: UnavailableLectureCatalog(),
        publishing: FakePublishEvents(scripted: publishing)
    )
    let model = AppModel(environment: environment, defaults: defaults.defaults)
    return (model, defaults)
}
