/// One publish outcome, as the app hears about it.
enum PublishEvent: Sendable {
    /// A publish finished, so the library is up to date.
    case succeeded
    /// A publish failed. The app keeps only that it failed, so the error's text never reaches a banner.
    case failed(any Error)
}

/// Where the app hears about publishing. The live app hears the pipeline's publisher (`PipelinePublishEvents`).
protocol PublishEventSource: Sendable {
    /// The events from now on, in order. The stream ends when there are no more.
    func events() -> AsyncStream<PublishEvent>
}
