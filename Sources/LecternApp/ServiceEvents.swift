/// A sign-in the app holds.
enum SignInService: Hashable, Sendable {
    case umich
    case google
}

/// One background event, as the app hears about it. Events carry no error text, token, URL, or cookie, so none of them can reach a banner.
enum ServiceEvent: Sendable, Equatable {
    /// A sign-in stopped working while the app was running, so the owner has to sign in again.
    case sessionExpired(SignInService)
    /// A background job failed on every try and stopped.
    case jobFailedRepeatedly
}

/// Where the app hears about sign-ins expiring and jobs failing in the background. The live app has no source yet, so it hears nothing; T-25 supplies the real one.
protocol ServiceEventSource: Sendable {
    /// The events from now on, in order. The stream ends when there are no more.
    func events() -> AsyncStream<ServiceEvent>
}

/// The source for a build with no background services wired in. It reports nothing and ends at once.
struct UnavailableServiceEvents: ServiceEventSource {
    func events() -> AsyncStream<ServiceEvent> {
        AsyncStream { $0.finish() }
    }
}
