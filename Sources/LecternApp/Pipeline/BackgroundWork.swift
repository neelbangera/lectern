import Foundation
import LecternCore
import LecternLeccap
import LecternLibrary
import LecternPlayer
import LecternSlides
import LecternTranscripts

/// The background work as the app sees it: started once the library opens, and told about sign-ins and setting changes.
@MainActor
protocol BackgroundWork: AnyObject {
    /// Starts the work on the opened database. `signedIn` lists the sign-ins held now, and `library` is where to publish, or nil while publishing is off.
    func start(database: LocalDatabase, signedIn: Set<SignInService>, library: URL?) async
    /// Records a sign-in or sign-out.
    func setSignedIn(_ signedIn: Bool, service: SignInService)
    /// Publishes to this checkout from now on, or stops publishing with nil.
    func setLibrary(_ checkout: URL?)
    /// The owner changed followed courses, a discussion section, or a slide folder.
    func coursesChanged()
    /// Checks for new recordings, captions, and slides now.
    func refresh()
    /// Commits and pushes files already written into the checkout.
    func publishWritten(_ paths: [String]) async
    /// Playback info for a recording, from the cache or the product API.
    func playbackInfo(recordingID: Int) async throws -> PlaybackInfo
    /// Signals that saved courses or recordings changed, from now on.
    func updates() -> AsyncStream<Void>
}

/// Background work for runs that have none, such as development runs and tests. Playback fails, and nothing else happens.
@MainActor
final class NoBackgroundWork: BackgroundWork {
    func start(database: LocalDatabase, signedIn: Set<SignInService>, library: URL?) async {}
    func setSignedIn(_ signedIn: Bool, service: SignInService) {}
    func setLibrary(_ checkout: URL?) {}
    func coursesChanged() {}
    func refresh() {}
    func publishWritten(_ paths: [String]) async {}

    func playbackInfo(recordingID: Int) async throws -> PlaybackInfo {
        throw ServiceError.notBuilt("Playback in this run")
    }

    func updates() -> AsyncStream<Void> {
        AsyncStream { $0.finish() }
    }
}

/// The real background work: a `Pipeline` on the UMich session, the Google Drive client, ffmpeg, and Parakeet.
@MainActor
final class LiveBackgroundWork: BackgroundWork {
    /// Events the app's banners and library listen to.
    let events = PipelineEvents()
    private let fetcher: any LeccapSessionFetcher
    private let drive: any DriveClient
    private let folders: PipelineFolders
    private var pipeline: Pipeline?
    private var checkout: URL?
    /// The last hand-over of a publisher to the pipeline, which `publishWritten` waits for.
    private var publisherChange: Task<Void, Never>?
    /// Makes the publisher for a checkout, with the callback that hears each batch's outcome. Tests pass a fake.
    var makePublisher: (URL, @escaping @Sendable ((any Error)?) -> Void) -> any LibraryPublishing = { folder, report in
        LibraryPublisher(checkout: folder, report: report)
    }

    /// Work that reads Leccap through `fetcher` and Drive through `drive`, keeping its files in `support`.
    init(fetcher: any LeccapSessionFetcher, drive: any DriveClient, support: URL) {
        self.fetcher = fetcher
        self.drive = drive
        folders = PipelineFolders(root: support)
    }

    func start(database: LocalDatabase, signedIn: Set<SignInService>, library: URL?) async {
        guard pipeline == nil else { return }
        var work = PipelineWork(
            database: database,
            fetcher: fetcher,
            drive: drive,
            converter: LibreOfficeConverter(),
            audio: AudioFetcher(),
            transcriber: ParakeetTranscriber(script: Self.parakeetScript()),
            words: .english,
            folders: folders
        )
        work.localVideo = { VideoCache.shared.storedFile(for: $0) }
        let pipeline = Pipeline(database: database, work: work, events: events, signedIn: signedIn)
        self.pipeline = pipeline
        await pipeline.start()
        setLibrary(library)
    }

    func setSignedIn(_ signedIn: Bool, service: SignInService) {
        guard let pipeline else { return }
        Task { await pipeline.setSignedIn(signedIn, service: service) }
    }

    func setLibrary(_ checkout: URL?) {
        guard let pipeline, checkout != self.checkout || checkout == nil else { return }
        self.checkout = checkout
        let events = events
        let publisher = checkout.map { folder in
            makePublisher(folder) { error in
                events.send(.publish(error.map { .failed($0) } ?? .succeeded))
            }
        }
        publisherChange = Task { await pipeline.setPublisher(publisher) }
    }

    func coursesChanged() {
        guard let pipeline else { return }
        Task { await pipeline.coursesChanged() }
    }

    func refresh() {
        guard let pipeline else { return }
        Task { await pipeline.refresh() }
    }

    /// Commits files already written, once the publisher from the last `setLibrary` has reached the pipeline. Without that wait, the import's files arrived before publishing was on and were dropped.
    func publishWritten(_ paths: [String]) async {
        await publisherChange?.value
        await pipeline?.publishWritten(paths)
    }

    func playbackInfo(recordingID: Int) async throws -> PlaybackInfo {
        guard let pipeline else { throw ServiceError.notBuilt("Playback before the library opens") }
        return try await pipeline.playbackInfo(recordingID: recordingID)
    }

    func updates() -> AsyncStream<Void> {
        let source = events.stream()
        return AsyncStream { continuation in
            let task = Task {
                for await case .libraryChanged in source {
                    continuation.yield()
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// The Parakeet helper: inside the built app, or in this checkout for `swift run` in debug builds.
    private static func parakeetScript() -> URL {
        if let bundled = Bundle.main.url(forResource: "transcribe", withExtension: "py", subdirectory: "parakeet") {
            return bundled
        }
        #if DEBUG
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "tools/parakeet/transcribe.py")
        #else
        return Bundle.main.bundleURL.appending(path: "Contents/Resources/parakeet/transcribe.py")
        #endif
    }
}
