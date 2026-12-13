import Foundation
import Testing
@testable import LecternTranscripts

/// A box: its size, its type, then `payload`.
private func box(_ type: String, _ payload: Data) -> Data {
    var data = Data()
    data.append(contentsOf: withUnsafeBytes(of: UInt32(payload.count + 8).bigEndian, Array.init))
    data.append(contentsOf: Array(type.utf8))
    return data + payload
}

/// A full box: version and flags (all zero), then `payload`.
private func fullBox(_ type: String, _ payload: Data) -> Data {
    box(type, Data(count: 4) + payload)
}

private func be32(_ values: [Int]) -> Data {
    values.reduce(into: Data()) { $0.append(contentsOf: withUnsafeBytes(of: UInt32($1).bigEndian, Array.init)) }
}

private func be64(_ values: [Int]) -> Data {
    values.reduce(into: Data()) { $0.append(contentsOf: withUnsafeBytes(of: UInt64($1).bigEndian, Array.init)) }
}

/// One track's `trak` box, with only the boxes the index reads.
private func trak(handler: String, offsets: [Int], runs: [(first: Int, samples: Int)], sizes: [Int], wide: Bool = false) -> Data {
    let hdlr = fullBox("hdlr", Data(count: 4) + Data(handler.utf8) + Data(count: 12))
    let chunkOffsets = wide
        ? fullBox("co64", be32([offsets.count]) + be64(offsets))
        : fullBox("stco", be32([offsets.count]) + be32(offsets))
    let stsc = fullBox("stsc", be32([runs.count]) + be32(runs.flatMap { [$0.first, $0.samples, 1] }))
    let stsz = fullBox("stsz", be32([0, sizes.count]) + be32(sizes))
    let stbl = box("stbl", fullBox("stsd", be32([0])) + stsc + stsz + chunkOffsets)
    return box("trak", box("mdia", hdlr + box("minf", stbl)))
}

/// A video track whose chunks must never be fetched.
private let videoTrak = trak(handler: "vide", offsets: [200, 2000], runs: [(1, 1)], sizes: [500, 600])

@Test func audioChunksComeFromTheSoundTrackOnly() throws {
    let audio = trak(handler: "soun", offsets: [100, 1000, 5000], runs: [(1, 2), (3, 1)], sizes: [10, 20, 30, 40, 50])
    let moov = fullBox("mvhd", Data(count: 96)) + videoTrak + audio

    let chunks = try mp4AudioChunks(moov: moov)

    #expect(chunks == [100...129, 1000...1069, 5000...5049])
}

@Test func wideChunkOffsetsAreRead() throws {
    let audio = trak(handler: "soun", offsets: [5_000_000_000], runs: [(1, 1)], sizes: [8], wide: true)

    #expect(try mp4AudioChunks(moov: audio) == [5_000_000_000...5_000_000_007])
}

@Test func fragmentedFilesAndFilesWithoutAudioAreUnsupported() {
    #expect(throws: MP4IndexError.unsupported) { try mp4AudioChunks(moov: videoTrak) }
    let audio = trak(handler: "soun", offsets: [100], runs: [(1, 1)], sizes: [10])
    #expect(throws: MP4IndexError.unsupported) { try mp4AudioChunks(moov: audio + box("mvex", Data())) }
}

@Test func tablesThatDontAddUpAreMalformed() {
    // Two chunks of two samples each need four sample sizes; there are three.
    let audio = trak(handler: "soun", offsets: [100, 200], runs: [(1, 2)], sizes: [10, 20, 30])
    #expect(throws: MP4IndexError.malformed) { try mp4AudioChunks(moov: audio) }
    // A box claiming more bytes than there are.
    #expect(throws: MP4IndexError.malformed) { try mp4AudioChunks(moov: audio.dropLast(4)) }
}

@Test func nearbyRangesJoinAndLongOnesSplit() {
    let ranges: [ClosedRange<Int64>] = [30...39, 0...9, 10...19]

    #expect(mergedRanges(ranges, gap: 0, longest: .max) == [0...19, 30...39])
    #expect(mergedRanges(ranges, gap: 10, longest: .max) == [0...39])
    #expect(mergedRanges(ranges, gap: 10, longest: 15) == [0...14, 15...29, 30...39])
}

@Test func boxHeadersReadLargeSizesAndToTheEnd() throws {
    let large = Data([0, 0, 0, 1]) + Data("mdat".utf8) + be64([1_000_000])
    #expect(try mp4BoxHeader(in: large, at: 0, fileEnd: 2_000_000) == MP4Box(type: "mdat", start: 16, end: 1_000_000))
    let open = Data([0, 0, 0, 0]) + Data("mdat".utf8)
    #expect(try mp4BoxHeader(in: open, at: 0, fileEnd: 500) == MP4Box(type: "mdat", start: 8, end: 500))
    #expect(try mp4BoxHeader(in: open, at: 4, fileEnd: 500) == nil)
}
