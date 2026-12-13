import Foundation

/// One stop in a recording where playback pauses for a free-response question about the idea that just ended.
public struct QuizCheckpoint: Codable, Sendable, Hashable, Identifiable {
    /// Stable id within its quiz, such as "q03".
    public var id: String
    /// Seconds into the recording where playback pauses: the end of a slide, example, or topic.
    public var time: Double
    /// Seconds where the part of the lecture this question covers starts.
    public var coversFrom: Double
    /// The question shown to the viewer.
    public var question: String
    /// What a sufficient answer must contain, for the grader. Never shown before the answer is revealed.
    public var keyPoints: [String]
    /// A short model answer, shown when the viewer asks to see it.
    public var modelAnswer: String

    /// Creates a checkpoint.
    public init(id: String, time: Double, coversFrom: Double, question: String, keyPoints: [String], modelAnswer: String) {
        self.id = id
        self.time = time
        self.coversFrom = coversFrom
        self.question = question
        self.keyPoints = keyPoints
        self.modelAnswer = modelAnswer
    }
}

/// The questions written for one recording.
public struct LectureQuiz: Codable, Sendable, Hashable {
    /// The recording's Leccap id.
    public var recordingID: Int
    /// Fingerprint of the transcript the questions came from, so a changed transcript gets new questions.
    public var transcriptFingerprint: String
    /// The model that wrote the questions, such as "opus".
    public var model: String
    /// When the questions were written.
    public var createdAt: Date
    /// The checkpoints, in time order.
    public var checkpoints: [QuizCheckpoint]

    /// Creates a quiz.
    public init(recordingID: Int, transcriptFingerprint: String, model: String, createdAt: Date, checkpoints: [QuizCheckpoint]) {
        self.recordingID = recordingID
        self.transcriptFingerprint = transcriptFingerprint
        self.model = model
        self.createdAt = createdAt
        self.checkpoints = checkpoints
    }
}

/// How well an answer covers a checkpoint's key points.
public enum QuizVerdict: String, Codable, Sendable, Hashable {
    /// Enough to continue.
    case sufficient
    /// On the right track, but something essential is missing or wrong.
    case partial
    /// Wrong or unrelated.
    case incorrect
}

/// The grader's reply to one answer.
public struct QuizFeedback: Codable, Sendable, Hashable {
    /// The verdict.
    public var verdict: QuizVerdict
    /// Feedback for the viewer. When the verdict isn't sufficient it names what's missing without giving the answer away.
    public var feedback: String

    /// Creates feedback.
    public init(verdict: QuizVerdict, feedback: String) {
        self.verdict = verdict
        self.feedback = feedback
    }
}

/// One answer the viewer submitted and the grader's reply.
public struct QuizAttempt: Codable, Sendable, Hashable {
    /// What the viewer wrote.
    public var answer: String
    /// The grader's reply.
    public var feedback: QuizFeedback
    /// When it was graded.
    public var at: Date

    /// Creates an attempt.
    public init(answer: String, feedback: QuizFeedback, at: Date) {
        self.answer = answer
        self.feedback = feedback
        self.at = at
    }
}

/// How a checkpoint ended.
public enum QuizResult: String, Codable, Sendable, Hashable {
    /// The viewer answered sufficiently.
    case passed
    /// The viewer asked to see the answer.
    case revealed
    /// The viewer skipped the question.
    case skipped
}

/// What happened at one checkpoint, logged for later spaced review.
public struct QuizOutcome: Codable, Sendable, Hashable {
    /// The recording's Leccap id.
    public var recordingID: Int
    /// The checkpoint's id.
    public var checkpointID: String
    /// The question, copied so the log stands alone.
    public var question: String
    /// Every graded answer, in order.
    public var attempts: [QuizAttempt]
    /// How it ended.
    public var result: QuizResult
    /// When it ended.
    public var at: Date

    /// Creates an outcome.
    public init(recordingID: Int, checkpointID: String, question: String, attempts: [QuizAttempt], result: QuizResult, at: Date) {
        self.recordingID = recordingID
        self.checkpointID = checkpointID
        self.question = question
        self.attempts = attempts
        self.result = result
        self.at = at
    }
}

/// What the question writer gets for one recording.
public struct QuizRequest: Sendable, Hashable {
    /// The recording's Leccap id.
    public var recordingID: Int
    /// The lecture's display title.
    public var title: String
    /// The transcript, in time order.
    public var transcript: [TranscriptSegment]
    /// Slide-change times from Leccap, the strongest sign of where one idea ends.
    public var slideTimes: [SlideTime]
    /// The text of the lecture's slides, when known.
    public var slideText: String?
    /// Lecture or discussion. A discussion gets fewer, deeper stops, one per worked problem.
    public var kind: RecordingKind

    /// Creates a request.
    public init(
        recordingID: Int,
        title: String,
        transcript: [TranscriptSegment],
        slideTimes: [SlideTime],
        slideText: String? = nil,
        kind: RecordingKind = .lecture
    ) {
        self.recordingID = recordingID
        self.title = title
        self.transcript = transcript
        self.slideTimes = slideTimes
        self.slideText = slideText
        self.kind = kind
    }
}

/// Writes a recording's checkpoints and questions. The app's writer runs Claude Code; tests use fakes.
public protocol QuizWriting: Sendable {
    /// Writes the quiz for one recording.
    func writeQuiz(for request: QuizRequest) async throws -> LectureQuiz
}

/// Grades a free-response answer. The app's grader runs Claude Code; tests use fakes.
public protocol QuizGrading: Sendable {
    /// Grades `answer` to `checkpoint`, given the transcript text the question covers and the viewer's earlier tries at it.
    func grade(_ answer: String, to checkpoint: QuizCheckpoint, excerpt: String, earlier: [QuizAttempt]) async throws -> QuizFeedback
}

/// The transcript text a checkpoint covers, one `[m:ss] words` line per segment that starts in `from..<to`.
public func quizExcerpt(of transcript: [TranscriptSegment], from: Double, to: Double) -> String {
    transcript
        .filter { $0.start >= from && $0.start < to }
        .map { segment in
            let seconds = Int(segment.start.rounded(.down))
            let clock = "\(seconds / 60):" + String(format: "%02d", seconds % 60)
            return "[\(clock)] \(segment.text)"
        }
        .joined(separator: "\n")
}
