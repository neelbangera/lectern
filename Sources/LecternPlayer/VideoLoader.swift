import AVFoundation
import Foundation
import Synchronization

/// Plays a recording while it downloads. The player reads through a resource loader, which serves bytes from a partly written file as ranges arrive. The download fetches several ranges at once, from the playback position onward, then wraps around until the whole file is in the cache.
///
/// One connection to Leccap's S3 gets about 0.5 MB/s and varies a lot; four together get about 1.3 MB/s, the line's limit to S3, and more add nothing (checked 2026-11-21). 2× needs about 0.36 MB/s.
final class VideoLoader: NSObject, AVAssetResourceLoaderDelegate, Sendable {
    /// The asset to play. It reads through this loader, which must stay alive as long as it does.
    let asset: AVURLAsset

    private let download: VideoDownload
    private let queue = DispatchQueue(label: "com.neelbangera.lectern.video-loader")
    /// The tasks serving each open request, so a cancelled request stops.
    private let serving = Mutex<[ObjectIdentifier: Task<Void, Never>]>([:])

    /// Starts nothing until the player asks for bytes.
    init(source: URL, cache: VideoCache) {
        var parts = URLComponents(url: source, resolvingAgainstBaseURL: false)
        // A scheme AVFoundation doesn't know sends every read to the delegate.
        parts?.scheme = "lectern-video"
        asset = AVURLAsset(url: parts?.url ?? source)
        download = VideoDownload(source: source, cache: cache)
        super.init()
        asset.resourceLoader.setDelegate(self, queue: queue)
    }

    /// Runs `action` once the whole recording is in the cache, or now if it already is.
    func whenComplete(_ action: @escaping @Sendable () -> Void) {
        Task { await download.whenComplete(action) }
    }

    /// Stops the download. An unfinished file is deleted.
    func stop() {
        serving.withLock { tasks in
            tasks.values.forEach { $0.cancel() }
            tasks = [:]
        }
        Task { await download.stop() }
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest) -> Bool {
        let request = LoadingRequest(request: loadingRequest)
        let id = ObjectIdentifier(loadingRequest)
        let task = Task { [weak self, download] in
            await Self.serve(request, from: download)
            self?.serving.withLock { _ = $0.removeValue(forKey: id) }
        }
        serving.withLock { $0[id] = task }
        return true
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, didCancel loadingRequest: AVAssetResourceLoadingRequest) {
        serving.withLock { $0.removeValue(forKey: ObjectIdentifier(loadingRequest))?.cancel() }
    }

    /// Answers one request: the file's type and length, then its bytes as they arrive.
    private static func serve(_ wrapped: LoadingRequest, from download: VideoDownload) async {
        let request = wrapped.request
        do {
            let size = try await download.prepare()
            if let info = request.contentInformationRequest {
                info.contentType = AVFileType.mp4.rawValue
                info.contentLength = size
                info.isByteRangeAccessSupported = true
            }
            if let data = request.dataRequest {
                var offset = data.currentOffset
                let end = data.requestsAllDataToEndOfResource ? size : min(size, data.requestedOffset + Int64(data.requestedLength))
                while offset < end {
                    try Task.checkCancellation()
                    let piece = try await download.read(from: offset, upTo: end)
                    data.respond(with: piece)
                    offset += Int64(piece.count)
                }
            }
            request.finishLoading()
        } catch {
            if !Task.isCancelled {
                request.finishLoading(with: error)
            }
        }
    }
}

/// A loading request handed to a task. AVFoundation lets its methods be called from any thread.
private struct LoadingRequest: @unchecked Sendable {
    let request: AVAssetResourceLoadingRequest
}

/// One recording's download into a `.part` file, in ranges, from the focus onward.
actor VideoDownload {
    /// Ranges fetched at once.
    static let connections = 4
    /// Bytes per range: about 1.5 seconds on one of four connections, so the first frame and a seek don't wait long. With 1 MB ranges the first frame took 7.5 s, since the player needs about 2 MB first.
    static let rangeSize: Int64 = 500_000

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        // Room for a range the player is waiting on beside the running ones.
        configuration.httpMaximumConnectionsPerHost = connections + 2
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    private let source: URL
    private let cache: VideoCache
    private var onComplete: (@Sendable () -> Void)?
    private var sizing: Task<Int64, Error>?
    private var size: Int64 = 0
    private var part: URL?
    private var handle: FileHandle?
    private var ranges: [ClosedRange<Int64>] = []
    private var done: [Bool] = []
    private var inFlight: Set<Int> = []
    /// The range playback needs next. Downloads start here.
    private var focus = 0
    private var waiters: [Int: [CheckedContinuation<Void, Error>]] = [:]
    private var workers: [Task<Void, Never>] = []
    private var isStopped = false
    private var isComplete = false

    init(source: URL, cache: VideoCache) {
        self.source = source
        self.cache = cache
    }

    /// Runs `action` once the whole file is in the cache, or now if it already is.
    func whenComplete(_ action: @escaping @Sendable () -> Void) {
        if isComplete {
            action()
        } else {
            onComplete = action
        }
    }

    /// The recording's size. The first call also opens the `.part` file and starts the download.
    func prepare() async throws -> Int64 {
        if handle != nil || isComplete { return size }
        let task = sizing ?? Task { try await Self.length(of: source) }
        sizing = task
        do {
            let length = try await task.value
            // Another caller may have opened the file while this one waited.
            if handle == nil, !isStopped {
                try open(size: length)
            }
            return length
        } catch {
            sizing = nil
            throw error
        }
    }

    /// The bytes from `offset` to the end of its range, or to `end` if that comes first, once that range has arrived. A range the player waits on is fetched at once, beside the running ones, and the download moves on from there, so a seek is quick.
    func read(from offset: Int64, upTo end: Int64) async throws -> Data {
        let index = Int(offset / Self.rangeSize)
        if !done[index] {
            focus = index
            if !inFlight.contains(index) {
                Task { await self.fetchUntilSaved(index) }
            }
            try await withCheckedThrowingContinuation { waiters[index, default: []].append($0) }
        }
        guard let handle else { throw CancellationError() }
        try handle.seek(toOffset: UInt64(offset))
        let stop = min(ranges[index].upperBound + 1, end)
        return try handle.read(upToCount: Int(stop - offset)) ?? Data()
    }

    /// Stops downloading, ends every wait, and deletes an unfinished file.
    func stop() {
        isStopped = true
        workers.forEach { $0.cancel() }
        workers = []
        for continuation in waiters.values.joined() {
            continuation.resume(throwing: CancellationError())
        }
        waiters = [:]
        try? handle?.close()
        handle = nil
        if !isComplete, let part {
            try? FileManager.default.removeItem(at: part)
        }
    }

    private func open(size: Int64) throws {
        let part = try cache.partFile(for: source)
        guard FileManager.default.createFile(atPath: part.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        handle = try FileHandle(forUpdating: part)
        self.part = part
        self.size = size
        ranges = byteRanges(size: size, rangeSize: Self.rangeSize)
        done = Array(repeating: false, count: ranges.count)
        workers = (0..<Self.connections).map { _ in Task { await self.work() } }
    }

    /// Fetches ranges until none is left. A failed range is tried again after a pause, so a dropped connection only delays playback.
    private func work() async {
        while !Task.isCancelled, let index = nextRange(done: done, inFlight: inFlight, focus: focus) {
            if await !fetch(index), !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    /// Fetches one range the player waits on, trying again after a pause until it's saved or the download stops, since the workers may all have finished.
    private func fetchUntilSaved(_ index: Int) async {
        while await !fetch(index), !isStopped {
            try? await Task.sleep(for: .seconds(2))
        }
    }

    /// Fetches and saves one range. Returns whether it worked; a failed range is left for the next try.
    private func fetch(_ index: Int) async -> Bool {
        guard !isStopped, !done[index], !inFlight.contains(index) else { return true }
        inFlight.insert(index)
        do {
            let data = try await Self.fetch(ranges[index], of: source)
            try save(data, at: index)
            return true
        } catch {
            inFlight.remove(index)
            return false
        }
    }

    private func save(_ data: Data, at index: Int) throws {
        guard let handle, !isStopped else { throw CancellationError() }
        try handle.seek(toOffset: UInt64(ranges[index].lowerBound))
        try handle.write(contentsOf: data)
        done[index] = true
        inFlight.remove(index)
        for continuation in waiters.removeValue(forKey: index) ?? [] {
            continuation.resume()
        }
        if !done.contains(false) {
            finish()
        }
    }

    /// Moves the whole file into the cache. Reads go on through the open handle, which follows the move.
    private func finish() {
        guard let part, let handle else { return }
        try? handle.synchronize()
        guard (try? cache.store(part, for: source)) != nil else { return }
        isComplete = true
        onComplete?()
    }

    /// The recording's size in bytes, from a `HEAD` request.
    private static func length(of url: URL) async throws -> Int64 {
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        let (_, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.expectedContentLength > 0 else {
            throw URLError(.badServerResponse)
        }
        return response.expectedContentLength
    }

    /// One range's bytes.
    private static func fetch(_ range: ClosedRange<Int64>, of url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue("bytes=\(range.lowerBound)-\(range.upperBound)", forHTTPHeaderField: "Range")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 206, data.count == range.count else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}

/// The range to fetch next: the first one at or after `focus` that isn't done or being fetched, then from the start. Nil when nothing is left to start.
func nextRange(done: [Bool], inFlight: Set<Int>, focus: Int) -> Int? {
    let start = min(max(focus, 0), done.count)
    return (Array(start..<done.count) + Array(0..<start)).first { !done[$0] && !inFlight.contains($0) }
}
