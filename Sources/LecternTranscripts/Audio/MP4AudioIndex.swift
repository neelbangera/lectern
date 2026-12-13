import Foundation

/// Why an MP4's audio couldn't be located from its index. The caller falls back to reading the whole file.
enum MP4IndexError: Error, Equatable {
    /// A box is cut short or its fields don't add up.
    case malformed
    /// No `moov` box, a fragmented file, or no audio track.
    case unsupported
}

/// One box in an MP4: its type, where its contents start, and where it ends, as offsets into the data it was read from.
struct MP4Box: Equatable {
    let type: String
    let start: Int
    let end: Int
}

/// Reads one box header at `offset` in `data`. `size == 0` means the box runs to `fileEnd`. Returns nil when the header itself doesn't fit in `data`.
func mp4BoxHeader(in data: Data, at offset: Int, fileEnd: Int) throws -> MP4Box? {
    guard offset + 8 <= data.count else { return nil }
    let size32 = data.bigEndian(UInt32.self, at: offset)
    let type = String(decoding: data[(data.startIndex + offset + 4)..<(data.startIndex + offset + 8)], as: UTF8.self)
    var header = 8
    var size: Int
    switch size32 {
    case 0:
        size = fileEnd - offset
    case 1:
        guard offset + 16 <= data.count else { return nil }
        size = Int(clamping: data.bigEndian(UInt64.self, at: offset + 8))
        header = 16
    default:
        size = Int(size32)
    }
    guard size >= header else { throw MP4IndexError.malformed }
    return MP4Box(type: type, start: offset + header, end: offset + size)
}

/// The boxes directly inside `start..<end` of `data`.
func mp4Children(of data: Data, from start: Int, to end: Int) throws -> [MP4Box] {
    var boxes: [MP4Box] = []
    var offset = start
    while offset + 8 <= end {
        guard let box = try mp4BoxHeader(in: data, at: offset, fileEnd: end), box.end <= end else {
            throw MP4IndexError.malformed
        }
        boxes.append(box)
        offset = box.end
    }
    return boxes
}

/// The byte ranges in the file that hold the audio samples, read from the `moov` box's sample tables, sorted and with overlaps merged.
///
/// `moov` is the box's contents, without its header. Ranges are file offsets, as the tables give them.
func mp4AudioChunks(moov: Data) throws -> [ClosedRange<Int64>] {
    let children = try mp4Children(of: moov, from: 0, to: moov.count)
    // A fragmented file keeps its samples in `moof` boxes, which these tables don't describe.
    if children.contains(where: { $0.type == "mvex" }) { throw MP4IndexError.unsupported }
    var chunks: [ClosedRange<Int64>] = []
    for trak in children where trak.type == "trak" {
        guard let mdia = try child("mdia", of: trak, in: moov),
              let hdlr = try child("hdlr", of: mdia, in: moov),
              hdlr.end - hdlr.start >= 12 else { continue }
        let handler = String(decoding: moov[(moov.startIndex + hdlr.start + 8)..<(moov.startIndex + hdlr.start + 12)], as: UTF8.self)
        guard handler == "soun" else { continue }
        guard let minf = try child("minf", of: mdia, in: moov), let stbl = try child("stbl", of: minf, in: moov) else {
            throw MP4IndexError.malformed
        }
        chunks += try sampleChunks(stbl: stbl, in: moov)
    }
    guard !chunks.isEmpty else { throw MP4IndexError.unsupported }
    return mergedRanges(chunks, gap: 0, longest: .max)
}

/// Sorts ranges and joins those that overlap or sit less than `gap` bytes apart, then splits any longer than `longest`, so they can be fetched side by side.
func mergedRanges(_ ranges: [ClosedRange<Int64>], gap: Int64, longest: Int64) -> [ClosedRange<Int64>] {
    var merged: [ClosedRange<Int64>] = []
    for range in ranges.sorted(by: { $0.lowerBound < $1.lowerBound }) {
        if let last = merged.last, range.lowerBound <= last.upperBound + 1 + gap {
            merged[merged.count - 1] = last.lowerBound...max(last.upperBound, range.upperBound)
        } else {
            merged.append(range)
        }
    }
    return merged.flatMap { range in
        stride(from: range.lowerBound, through: range.upperBound, by: Int(longest)).map { start in
            start...(range.upperBound - start < longest ? range.upperBound : start + longest - 1)
        }
    }
}

/// The first child box of `parent` with this type.
private func child(_ type: String, of parent: MP4Box, in data: Data) throws -> MP4Box? {
    try mp4Children(of: data, from: parent.start, to: parent.end).first { $0.type == type }
}

/// Each chunk's byte range, from a track's chunk offsets (`stco` or `co64`), samples per chunk (`stsc`), and sample sizes (`stsz`).
private func sampleChunks(stbl: MP4Box, in data: Data) throws -> [ClosedRange<Int64>] {
    let boxes = try mp4Children(of: data, from: stbl.start, to: stbl.end)
    func box(_ type: String) -> MP4Box? { boxes.first { $0.type == type } }

    // Chunk offsets. Each full box starts with 4 bytes of version and flags, then an entry count.
    let offsets: [Int64]
    if let stco = box("stco") {
        let count = try entryCount(stco, in: data, entrySize: 4)
        offsets = (0..<count).map { Int64(data.bigEndian(UInt32.self, at: stco.start + 8 + $0 * 4)) }
    } else if let co64 = box("co64") {
        let count = try entryCount(co64, in: data, entrySize: 8)
        offsets = (0..<count).map { Int64(clamping: data.bigEndian(UInt64.self, at: co64.start + 8 + $0 * 8)) }
    } else {
        throw MP4IndexError.malformed
    }

    // Runs of chunks with the same number of samples: first chunk (from 1) and samples per chunk.
    guard let stsc = box("stsc") else { throw MP4IndexError.malformed }
    let runCount = try entryCount(stsc, in: data, entrySize: 12)
    let runs = (0..<runCount).map { index -> (first: Int, samples: Int) in
        let at = stsc.start + 8 + index * 12
        return (Int(data.bigEndian(UInt32.self, at: at)), Int(data.bigEndian(UInt32.self, at: at + 4)))
    }

    // Sample sizes: one size for every sample, or a table after the count.
    guard let stsz = box("stsz"), stsz.end - stsz.start >= 12 else { throw MP4IndexError.malformed }
    let fixedSize = Int64(data.bigEndian(UInt32.self, at: stsz.start + 4))
    let sampleCount = Int(data.bigEndian(UInt32.self, at: stsz.start + 8))
    if fixedSize == 0 {
        guard stsz.end - stsz.start >= 12 + sampleCount * 4 else { throw MP4IndexError.malformed }
    }
    func sampleSize(_ index: Int) -> Int64 {
        fixedSize != 0 ? fixedSize : Int64(data.bigEndian(UInt32.self, at: stsz.start + 12 + index * 4))
    }

    var chunks: [ClosedRange<Int64>] = []
    var sample = 0
    var run = 0
    for (index, offset) in offsets.enumerated() {
        while run + 1 < runs.count && runs[run + 1].first <= index + 1 {
            run += 1
        }
        guard !runs.isEmpty, runs[run].first <= index + 1 else { throw MP4IndexError.malformed }
        let samples = runs[run].samples
        guard sample + samples <= sampleCount else { throw MP4IndexError.malformed }
        let length = (sample..<(sample + samples)).reduce(Int64(0)) { $0 + sampleSize($1) }
        sample += samples
        if length > 0 {
            chunks.append(offset...(offset + length - 1))
        }
    }
    return chunks
}

/// A full box's entry count, checked against the box's length so every entry can be read.
private func entryCount(_ box: MP4Box, in data: Data, entrySize: Int) throws -> Int {
    guard box.end - box.start >= 8 else { throw MP4IndexError.malformed }
    let count = Int(data.bigEndian(UInt32.self, at: box.start + 4))
    guard box.end - box.start >= 8 + count * entrySize else { throw MP4IndexError.malformed }
    return count
}

extension Data {
    /// A big-endian integer at `offset` from the start of the data. The caller checks the bounds.
    fileprivate func bigEndian<Value: FixedWidthInteger>(_ type: Value.Type, at offset: Int) -> Value {
        var value = Value.zero
        let start = startIndex + offset
        for byte in self[start..<(start + MemoryLayout<Value>.size)] {
            value = value << 8 | Value(byte)
        }
        return value
    }
}
