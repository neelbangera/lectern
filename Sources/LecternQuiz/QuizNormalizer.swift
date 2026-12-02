import CryptoKit
import Foundation
import LecternCore

/// One checkpoint as the question writer returned it, before cleanup.
public struct CheckpointDraft: Codable, Sendable, Hashable {
    /// Seconds into the recording where the writer wants to pause.
    public var time: Double
    /// The question.
    public var question: String
    /// What a sufficient answer must contain.
    public var keyPoints: [String]
    /// A short model answer.
    public var modelAnswer: String

    /// Creates a draft.
    public init(time: Double, question: String, keyPoints: [String], modelAnswer: String) {
        self.time = time
        self.question = question
        self.keyPoints = keyPoints
        self.modelAnswer = modelAnswer
    }
}

/// Turns the writer's drafts into checkpoints that sit on real breaks and are spaced apart.
public enum QuizNormalizer {
    /// A draft within this many seconds of a slide change moves onto it.
    public static let slideSnapWindow: Double = 15
    /// Stops closer than this to the previous one (or to the start) are dropped.
    public static let minimumGap: Double = 120

    /// Sorts, clamps into the recording, snaps to a slide change or segment end, drops empty and crowded stops, and assigns ids and `coversFrom`.
    public static func normalize(
        _ drafts: [CheckpointDraft],
        transcript: [TranscriptSegment],
        slideTimes: [SlideTime]
    ) -> [QuizCheckpoint] {
        let length = recordingLength(transcript: transcript, slideTimes: slideTimes)
        let breaks = segmentEnds(transcript)
        let slides = slideTimes.map(\.seconds).filter { $0 > 0 }

        let placed: [CheckpointDraft] = drafts.compactMap { draft in
            let question = draft.question.trimmingCharacters(in: .whitespacesAndNewlines)
            let keyPoints = draft.keyPoints
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            guard !question.isEmpty, !keyPoints.isEmpty, draft.time.isFinite else { return nil }
            let clamped = min(max(draft.time, 0), length)
            let time = snap(clamped, slides: slides, segmentEnds: breaks)
            return CheckpointDraft(
                time: time,
                question: question,
                keyPoints: keyPoints,
                modelAnswer: draft.modelAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
        .sorted { $0.time < $1.time }

        var checkpoints: [QuizCheckpoint] = []
        var previous: Double = 0
        for draft in placed where draft.time - previous >= minimumGap {
            checkpoints.append(QuizCheckpoint(
                id: String(format: "q%02d", checkpoints.count + 1),
                time: draft.time,
                coversFrom: previous,
                question: draft.question,
                keyPoints: draft.keyPoints,
                modelAnswer: draft.modelAnswer
            ))
            previous = draft.time
        }
        return checkpoints
    }

    /// The nearest slide change within `slideSnapWindow`, else the nearest segment end, else `time` itself.
    static func snap(_ time: Double, slides: [Double], segmentEnds: [Double]) -> Double {
        if let slide = nearest(to: time, in: slides), abs(slide - time) <= slideSnapWindow {
            return slide
        }
        return nearest(to: time, in: segmentEnds) ?? time
    }

    private static func nearest(to time: Double, in values: [Double]) -> Double? {
        values.min { abs($0 - time) < abs($1 - time) }
    }

    /// Where each segment ends: its `end`, else the next segment's start, else its own start.
    static func segmentEnds(_ transcript: [TranscriptSegment]) -> [Double] {
        let sorted = transcript.sorted { $0.start < $1.start }
        return sorted.indices.map { index in
            sorted[index].end ?? (index + 1 < sorted.count ? sorted[index + 1].start : sorted[index].start)
        }
    }

    /// The last moment the transcript or slides know about.
    static func recordingLength(transcript: [TranscriptSegment], slideTimes: [SlideTime]) -> Double {
        let transcriptEnd = transcript.map { $0.end ?? $0.start }.max() ?? 0
        let slideEnd = slideTimes.map(\.seconds).max() ?? 0
        return max(transcriptEnd, slideEnd)
    }
}

extension LectureQuiz {
    /// SHA-256 hex of each segment's start and text. A cached quiz whose fingerprint differs came from another transcript.
    public static func fingerprint(of transcript: [TranscriptSegment]) -> String {
        var hasher = SHA256()
        for segment in transcript {
            hasher.update(data: Data(String(format: "%.3f", segment.start).utf8))
            hasher.update(data: Data([0x09]))
            hasher.update(data: Data(segment.text.utf8))
            hasher.update(data: Data([0x0A]))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
