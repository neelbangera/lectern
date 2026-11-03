import AppKit
import LecternCore
import Observation

/// Loads whiteboard images from S3: the one on show, plus a few ahead, with a small memory and disk cache.
@MainActor
@Observable
final class WhiteboardStore {
    /// How many images past the current one are fetched ahead of time.
    private static let prefetchCount = 3
    /// How many images behind the current one stay in memory. Each decodes to about 34 MB.
    private static let keptBehind = 1

    /// The image on show. Stays on the previous image until the next one arrives.
    private(set) var image: NSImage?
    /// Whether the image on show should have changed but couldn't load.
    private(set) var failed = false

    @ObservationIgnored private let urls: [URL]
    @ObservationIgnored private let session: URLSession
    @ObservationIgnored private var images: [Int: NSImage] = [:]
    @ObservationIgnored private var loading: Set<Int> = []
    @ObservationIgnored private var wanted: Int?

    /// Creates a store for one recording's image list. Nothing loads until `show` is called.
    init(images: [WhiteboardImage], folder: URL?) {
        urls = folder.map { folder in images.map { folder.appending(path: $0.file) } } ?? []
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(
            memoryCapacity: 0,
            diskCapacity: 200_000_000,
            directory: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
                .appending(path: "Lectern/whiteboard", directoryHint: .isDirectory)
        )
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        session = URLSession(configuration: configuration)
    }

    /// Stops any loads in progress.
    func stop() {
        session.invalidateAndCancel()
    }

    /// Shows the image at `index`, or nothing for nil, and fetches the next few.
    func show(_ index: Int?) {
        wanted = index
        guard let index, urls.indices.contains(index) else {
            image = nil
            failed = false
            return
        }
        if let cached = images[index] {
            image = cached
            failed = false
        } else {
            load(index)
        }
        for ahead in (index + 1)...(index + Self.prefetchCount) where urls.indices.contains(ahead) {
            load(ahead)
        }
        let kept = (index - Self.keptBehind)...(index + Self.prefetchCount)
        images = images.filter { kept.contains($0.key) }
    }

    private func load(_ index: Int) {
        guard images[index] == nil, !loading.contains(index) else { return }
        loading.insert(index)
        let url = urls[index]
        Task {
            defer { loading.remove(index) }
            let loaded: NSImage?
            do {
                let (data, response) = try await session.data(from: url)
                let succeeded = (response as? HTTPURLResponse)?.statusCode == 200
                loaded = succeeded ? NSImage(data: data) : nil
            } catch {
                loaded = nil
            }
            if let loaded {
                images[index] = loaded
            }
            guard wanted == index else { return }
            failed = loaded == nil
            if let loaded {
                image = loaded
            }
        }
    }
}
