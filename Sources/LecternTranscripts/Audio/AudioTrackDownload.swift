import Foundation

/// Saves a local copy of a recording that holds everything ffmpeg needs to copy its audio track.
public protocol AudioTrackDownloading: Sendable {
    /// Writes `source`'s copy to `file`. Throws `MP4IndexError` when the file's layout isn't one it can read, so the caller can read the whole file instead.
    func download(_ source: URL, to file: URL) async throws
}

/// Downloads only the parts of an MP4 that ffmpeg reads for `-vn -c:a copy`: the boxes up to and including `moov`, and the audio chunks its sample tables point to. They're written at their own offsets in a sparse file of the full length, so the holes where video was cost no disk space.
///
/// A lecture's audio is about 6% of the file. Leccap's S3 serves one connection at about 0.35 MB/s, so ffmpeg reading the whole 800 MB file took about 40 minutes. The audio's 9,400 chunks fetched over 16 connections took about a minute (checked 2026-11-21). Each request is latency-bound, so more connections help nearly linearly.
public struct AudioTrackDownload: AudioTrackDownloading {
    /// Requests in flight at once.
    static let connections = 16
    /// Chunks closer than this are fetched in one request, since the extra bytes cost less than another round trip.
    static let joinGap: Int64 = 4_096
    /// The longest single request, so long runs of audio still spread across connections.
    static let longestRequest: Int64 = 1_000_000
    /// Bytes read first, which hold the `ftyp` and, in a fast-start file, the `moov` header.
    static let headLength = 65_536
    /// Tries per request before the download fails.
    static let attempts = 3

    private let session: URLSession

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpMaximumConnectionsPerHost = Self.connections
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 30
        session = URLSession(configuration: configuration)
    }

    public func download(_ source: URL, to file: URL) async throws {
        let (head, total) = try await fetchHead(source)
        let moov = try await findMoov(source, head: head, total: total)

        guard FileManager.default.createFile(atPath: file.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.truncate(atOffset: UInt64(total))
        let writer = OffsetWriter(descriptor: handle.fileDescriptor)
        try writer.write(head, at: 0)
        try writer.write(moov.box, at: moov.offset)

        let chunks = try mp4AudioChunks(moov: moov.box.dropFirst(moov.headerLength))
        let requests = mergedRanges(chunks, gap: Self.joinGap, longest: Self.longestRequest)
        try await withThrowingTaskGroup(of: Void.self) { group in
            var pending = requests.makeIterator()
            func startNext() -> Bool {
                guard let range = pending.next() else { return false }
                group.addTask {
                    let data = try await fetch(range, of: source)
                    try writer.write(data, at: range.lowerBound)
                }
                return true
            }
            for _ in 0..<Self.connections {
                guard startNext() else { break }
            }
            while try await group.next() != nil {
                _ = startNext()
            }
        }
    }

    /// The first `headLength` bytes and the file's full length, from the range response's `Content-Range`.
    private func fetchHead(_ source: URL) async throws -> (Data, Int64) {
        let (data, response) = try await send(source, range: 0...Int64(Self.headLength - 1))
        guard let total = response.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last.flatMap({ Int64($0) }) else {
            throw MP4IndexError.unsupported
        }
        return (data, total)
    }

    /// The `moov` box, header included, with its file offset and header length. Walks the top-level boxes from the head, fetching each header past it, so a file that keeps `moov` at the end works too.
    private func findMoov(_ source: URL, head: Data, total: Int64) async throws -> (box: Data, offset: Int64, headerLength: Int) {
        var offset: Int64 = 0
        while offset < total {
            let header: MP4Box
            let window: Data
            if let box = try mp4BoxHeader(in: head, at: Int(offset), fileEnd: Int(total)) {
                header = box
                window = head
            } else {
                // A header past the head: fetch just it, then read it as if it started at 0.
                let bytes = try await fetch(offset...min(offset + 15, total - 1), of: source)
                guard let box = try mp4BoxHeader(in: bytes, at: 0, fileEnd: Int(total - offset)) else { throw MP4IndexError.malformed }
                header = MP4Box(type: box.type, start: box.start + Int(offset), end: box.end + Int(offset))
                window = Data()
            }
            if header.type == "moov" {
                let headerLength = header.start - Int(offset)
                let range = offset...Int64(header.end - 1)
                if Int64(window.count) > range.upperBound {
                    return (window[Int(range.lowerBound)...Int(range.upperBound)], offset, headerLength)
                }
                return (try await fetch(range, of: source), offset, headerLength)
            }
            offset = Int64(header.end)
        }
        throw MP4IndexError.unsupported
    }

    /// One range's bytes, tried up to `attempts` times.
    private func fetch(_ range: ClosedRange<Int64>, of source: URL) async throws -> Data {
        var attempt = 1
        while true {
            do {
                let (data, _) = try await send(source, range: range)
                guard data.count == range.count else { throw URLError(.badServerResponse) }
                return data
            } catch let error as URLError where attempt < Self.attempts && error.code != .cancelled {
                attempt += 1
                try await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// One `GET` for a byte range. Anything but `206 Partial Content` throws.
    private func send(_ source: URL, range: ClosedRange<Int64>) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: source)
        request.setValue("bytes=\(range.lowerBound)-\(range.upperBound)", forHTTPHeaderField: "Range")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 206 else {
            throw URLError(.badServerResponse)
        }
        return (data, http)
    }
}

/// Writes at file offsets with `pwrite`, which is safe from several tasks at once.
private struct OffsetWriter: Sendable {
    let descriptor: Int32

    func write(_ data: Data, at offset: Int64) throws {
        try data.withUnsafeBytes { buffer in
            var written = 0
            while written < buffer.count {
                let result = pwrite(descriptor, buffer.baseAddress! + written, buffer.count - written, off_t(offset) + off_t(written))
                guard result > 0 else { throw CocoaError(.fileWriteUnknown) }
                written += result
            }
        }
    }
}
