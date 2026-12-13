import CryptoKit
import Foundation

/// Whole recordings kept on disk, so playback at any speed, and any seek, never waits on the network. `VideoLoader` writes a recording here as it plays. The least recently opened files are removed once the folder passes `limit`.
public struct VideoCache: Sendable {
    /// The app's cache: `~/Library/Caches/Lectern/videos`, up to 6 GB (about seven lectures).
    public static let shared = VideoCache(
        folder: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appending(path: "Lectern/videos", directoryHint: .isDirectory),
        limit: 6_000_000_000
    )

    let folder: URL
    /// The most bytes the folder keeps after a download. The file just downloaded is always kept.
    let limit: Int64

    public init(folder: URL, limit: Int64) {
        self.folder = folder
        self.limit = limit
    }

    /// The file for `url`, named by a hash so the folder never shows the recording's URL.
    func file(for url: URL) -> URL {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return folder.appending(path: "\(name).\(url.pathExtension.isEmpty ? "mp4" : url.pathExtension)")
    }

    /// Where `url` is written while it downloads. It becomes `file(for:)` only when complete.
    func partFile(for url: URL) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return file(for: url).appendingPathExtension("part")
    }

    /// The downloaded file for `url`, or nil. Marks it as just opened, so it's the last to be removed.
    public func cachedFile(for url: URL) -> URL? {
        let file = file(for: url)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        return file
    }

    /// The downloaded file for `url`, or nil, without marking it as opened. For readers other than the player, such as the audio fetch.
    public func storedFile(for url: URL) -> URL? {
        let file = file(for: url)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    /// Deletes `.part` files left by a download the app quit or crashed during. Call at launch, before any recording opens.
    public func removeUnfinishedDownloads() {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for url in urls where url.pathExtension == "part" {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Moves a finished `.part` file into place, then trims the folder.
    func store(_ part: URL, for url: URL) throws {
        let file = file(for: url)
        try? FileManager.default.removeItem(at: file)
        try FileManager.default.moveItem(at: part, to: file)
        trim(keeping: file)
    }

    /// Removes the least recently opened files until the folder fits `limit`.
    private func trim(keeping kept: URL) {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        let files = urls.compactMap { url -> CachedVideo? in
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
            return CachedVideo(url: url, size: Int64(values.fileSize ?? 0), opened: values.contentModificationDate ?? .distantPast)
        }
        for url in videosToRemove(files, limit: limit, keeping: kept) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}

/// The byte ranges that cover a file of `size` bytes, in order, each at most `rangeSize` long.
func byteRanges(size: Int64, rangeSize: Int64) -> [ClosedRange<Int64>] {
    stride(from: 0, to: size, by: Int(rangeSize)).map { start in
        start...min(start + rangeSize, size) - 1
    }
}

/// One downloaded recording, for choosing what to remove.
struct CachedVideo: Equatable {
    let url: URL
    let size: Int64
    /// When it was last opened.
    let opened: Date
}

/// The files to remove so the rest fit in `limit`, least recently opened first. `kept` is never removed, even when it alone passes the limit.
func videosToRemove(_ files: [CachedVideo], limit: Int64, keeping kept: URL) -> [URL] {
    var total = files.reduce(0) { $0 + $1.size }
    var removed: [URL] = []
    for file in files.sorted(by: { $0.opened < $1.opened }) where total > limit && file.url != kept {
        total -= file.size
        removed.append(file.url)
    }
    return removed
}
