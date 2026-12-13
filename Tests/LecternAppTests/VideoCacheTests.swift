import Foundation
import Testing
@testable import LecternApp
@testable import LecternPlayer

private func video(_ name: String, size: Int64, openedDaysAgo days: Double) -> CachedVideo {
    CachedVideo(url: URL(fileURLWithPath: "/cache/\(name).mp4"), size: size, opened: Date(timeIntervalSinceNow: -days * 86_400))
}

@Suite("Video cache")
struct VideoCacheTests {
    @Test("Nothing is removed while the folder fits the limit")
    func underLimitKeepsAll() {
        let files = [video("a", size: 4, openedDaysAgo: 2), video("b", size: 4, openedDaysAgo: 1)]
        #expect(videosToRemove(files, limit: 10, keeping: files[1].url).isEmpty)
    }

    @Test("The least recently opened files go first, until the rest fit")
    func removesOldestFirst() {
        let old = video("old", size: 4, openedDaysAgo: 3)
        let middle = video("middle", size: 4, openedDaysAgo: 2)
        let recent = video("recent", size: 4, openedDaysAgo: 1)
        let new = video("new", size: 4, openedDaysAgo: 0)
        #expect(videosToRemove([recent, new, old, middle], limit: 8, keeping: new.url) == [old.url, middle.url])
    }

    @Test("The file just downloaded stays even when it alone passes the limit")
    func keepsTheNewFile() {
        let old = video("old", size: 4, openedDaysAgo: 1)
        let huge = video("huge", size: 20, openedDaysAgo: 2)
        #expect(videosToRemove([old, huge], limit: 10, keeping: huge.url) == [old.url])
    }

    @Test("A recording's file is named by a hash, never by its URL, and keeps the extension")
    func fileNameHidesTheURL() {
        let cache = VideoCache(folder: URL(fileURLWithPath: "/cache"), limit: 1)
        let url = URL(string: "https://example.com/media/site/recording.mp4")!
        let file = cache.file(for: url)
        #expect(file.pathExtension == "mp4")
        #expect(!file.lastPathComponent.contains("recording"))
        #expect(file == cache.file(for: url))
    }
}

@Suite("Video download ranges")
struct VideoRangeTests {
    @Test("Ranges cover the file exactly, with a shorter last range")
    func rangesCoverTheFile() {
        #expect(byteRanges(size: 25, rangeSize: 10) == [0...9, 10...19, 20...24])
    }

    @Test("A file that divides evenly has no empty last range")
    func evenSplit() {
        #expect(byteRanges(size: 20, rangeSize: 10) == [0...9, 10...19])
    }

    @Test("An empty file has no ranges")
    func emptyFile() {
        #expect(byteRanges(size: 0, rangeSize: 10).isEmpty)
    }
}

@Suite("Video download order")
struct VideoRangeOrderTests {
    @Test("The next range is the first one at or after the playback position that isn't done or being fetched")
    func startsAtTheFocus() {
        let done = [true, false, false, true, false]
        #expect(nextRange(done: done, inFlight: [], focus: 2) == 2)
        #expect(nextRange(done: done, inFlight: [2], focus: 2) == 4)
    }

    @Test("After the end it wraps to the earliest range still missing")
    func wrapsAround() {
        #expect(nextRange(done: [false, true, true], inFlight: [], focus: 2) == 0)
    }

    @Test("Nothing is left when every range is done or being fetched")
    func nothingLeft() {
        #expect(nextRange(done: [true, false], inFlight: [1], focus: 0) == nil)
        #expect(nextRange(done: [], inFlight: [], focus: 0) == nil)
    }
}

private let manualVideo = ProcessInfo.processInfo.environment["LECTERN_MANUAL_VIDEO"]

/// Downloads the whole test lecture (`media/dev/lecture.json`) into a temporary cache, with no window, and checks the finished file. Takes about 11 minutes.
@Test(.enabled(if: manualVideo != nil, "set LECTERN_MANUAL_VIDEO=1"), .timeLimit(.minutes(30)))
func manualWholeVideoDownload() async throws {
    let source = try DevelopmentLecture.load().info.mp4URL
    let folder = FileManager.default.temporaryDirectory.appending(path: "lectern-video-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let cache = VideoCache(folder: folder, limit: 10_000_000_000)
    let download = VideoDownload(source: source, cache: cache)
    let started = ContinuousClock.now
    let size = try await download.prepare()
    await withCheckedContinuation { continuation in
        Task { await download.whenComplete { continuation.resume() } }
    }
    let file = try #require(cache.cachedFile(for: source))
    let written = try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int64
    print("downloaded \(size / 1_000_000) MB in \(started.duration(to: .now))")
    #expect(written == size)
    #expect(!FileManager.default.fileExists(atPath: file.path + ".part"))
}
