/// One publish outcome, as the app hears about it.
enum PublishEvent: Sendable {
    /// A publish finished, so the library is up to date.
    case succeeded
    /// A publish failed. The app keeps only that it failed, so the error's text never reaches a banner.
    case failed(any Error)
}

/// Where the app hears about publishing. The live app has no publisher yet, so it hears nothing; T-25 supplies the real one.
protocol PublishEventSource: Sendable {
    /// The events from now on, in order. The stream ends when there are no more.
    func events() -> AsyncStream<PublishEvent>
}

/// The publish source for a build with no publisher. It reports nothing and ends at once.
struct UnavailablePublishEvents: PublishEventSource {
    func events() -> AsyncStream<PublishEvent> {
        AsyncStream { $0.finish() }
    }
}
