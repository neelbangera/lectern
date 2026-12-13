@preconcurrency import AVFoundation
import Foundation

/// Extracts and compresses the audio track of a media file or URL into speech-quality mono AAC `.m4a`.
public protocol AudioConverting: Sendable {
    /// Reads `source`'s audio track and writes mono speech-quality AAC to `destination`.
    func convertToSpeechM4A(from source: URL, to destination: URL) async throws
}

/// Converts any audio or video input to mono 32 kbps AAC `.m4a` using Apple's built-in AVFoundation — no `ffmpeg` needed.
public struct AVFoundationAudioConverter: AudioConverting {
    private let sampleRate: Double
    private let bitRate: Int

    /// Creates a converter targeting mono AAC at `sampleRate` Hz and `bitRate` bps (default: 24 kHz, 32 kbps).
    public init(sampleRate: Double = 24_000, bitRate: Int = 32_000) {
        self.sampleRate = sampleRate
        self.bitRate = bitRate
    }

    public func convertToSpeechM4A(from source: URL, to destination: URL) async throws {
        try Task.checkCancellation()
        let asset = AVURLAsset(url: source)
        let audioTracks: [AVAssetTrack]
        do {
            audioTracks = try await asset.loadTracks(withMediaType: .audio)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw AudioError.failed(stage: "compress", status: -1, detail: Self.scrub(error.localizedDescription))
        }
        guard let audioTrack = audioTracks.first else {
            throw AudioError.failed(stage: "compress", status: -1, detail: "No audio track found")
        }

        let reader: AVAssetReader
        do {
            reader = try AVAssetReader(asset: asset)
        } catch {
            throw AudioError.failed(stage: "compress", status: -1, detail: Self.scrub(error.localizedDescription))
        }
        let readerSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
            AVNumberOfChannelsKey: 1,
            AVSampleRateKey: sampleRate,
        ]
        let readerOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: readerSettings)
        readerOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(readerOutput) else {
            throw AudioError.failed(stage: "compress", status: -1, detail: "Couldn't read the recording's audio track")
        }
        reader.add(readerOutput)

        try? FileManager.default.removeItem(at: destination)
        let writer: AVAssetWriter
        do {
            writer = try AVAssetWriter(outputURL: destination, fileType: .m4a)
        } catch {
            throw AudioError.failed(stage: "compress", status: -1, detail: Self.scrub(error.localizedDescription))
        }
        let writerSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVNumberOfChannelsKey: 1,
            AVSampleRateKey: sampleRate,
            AVEncoderBitRateKey: bitRate,
        ]
        let writerInput = AVAssetWriterInput(mediaType: .audio, outputSettings: writerSettings)
        writerInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(writerInput) else {
            throw AudioError.failed(stage: "compress", status: -1, detail: "Couldn't configure AAC audio writer")
        }
        writer.add(writerInput)

        guard reader.startReading() else {
            let detail = reader.error.map { Self.scrub($0.localizedDescription) } ?? "Couldn't start reading audio"
            throw AudioError.failed(stage: "compress", status: -1, detail: detail)
        }
        guard writer.startWriting() else {
            reader.cancelReading()
            let detail = writer.error.map { Self.scrub($0.localizedDescription) } ?? "Couldn't start writing audio"
            throw AudioError.failed(stage: "compress", status: -1, detail: detail)
        }
        writer.startSession(atSourceTime: .zero)

        let box = TranscodeState(reader: reader, output: readerOutput, writer: writer, input: writerInput)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                box.start(continuation: continuation)
            }
        } onCancel: {
            box.cancel()
        }

        if Task.isCancelled {
            try? FileManager.default.removeItem(at: destination)
            throw CancellationError()
        }
        if reader.status == .failed {
            try? FileManager.default.removeItem(at: destination)
            let detail = reader.error.map { Self.scrub($0.localizedDescription) } ?? "Audio decoding failed"
            throw AudioError.failed(stage: "compress", status: -1, detail: detail)
        }
        if writer.status != .completed {
            try? FileManager.default.removeItem(at: destination)
            let detail = writer.error.map { Self.scrub($0.localizedDescription) } ?? "Audio encoding failed"
            throw AudioError.failed(stage: "compress", status: -1, detail: detail)
        }
    }

    /// Strips any URL-looking token so signed recording URLs never reach an error message.
    static func scrub(_ message: String) -> String {
        let last = message.split(whereSeparator: \.isNewline).last ?? ""
        let cleaned = last.split(separator: " ").filter { !$0.contains("://") }.joined(separator: " ")
        return cleaned.isEmpty ? "Audio conversion failed" : cleaned
    }
}

/// Coordinates AVAssetReader -> AVAssetWriter pumping on a serial queue with safe cancellation.
private final class TranscodeState: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.neelbangera.lectern.audio-convert", qos: .userInitiated)
    private let reader: AVAssetReader
    private let output: AVAssetReaderTrackOutput
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private var finished = false
    private var cancelled = false

    init(
        reader: AVAssetReader,
        output: AVAssetReaderTrackOutput,
        writer: AVAssetWriter,
        input: AVAssetWriterInput
    ) {
        self.reader = reader
        self.output = output
        self.writer = writer
        self.input = input
    }

    func start(continuation: CheckedContinuation<Void, Error>) {
        input.requestMediaDataWhenReady(on: queue) { [self] in
            if finished { return }
            if cancelled {
                complete(continuation: continuation, error: CancellationError())
                return
            }
            while input.isReadyForMoreMediaData {
                if cancelled {
                    complete(continuation: continuation, error: CancellationError())
                    return
                }
                if let sample = output.copyNextSampleBuffer() {
                    if !input.append(sample) {
                        complete(continuation: continuation, error: nil)
                        return
                    }
                } else {
                    complete(continuation: continuation, error: nil)
                    return
                }
            }
        }
    }

    func cancel() {
        queue.async { [self] in
            cancelled = true
            reader.cancelReading()
            writer.cancelWriting()
        }
    }

    private func complete(continuation: CheckedContinuation<Void, Error>, error: Error?) {
        guard !finished else { return }
        finished = true
        input.markAsFinished()
        if let error {
            reader.cancelReading()
            writer.cancelWriting()
            continuation.resume(throwing: error)
            return
        }
        writer.finishWriting {
            continuation.resume()
        }
    }
}
