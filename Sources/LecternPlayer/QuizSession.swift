import Foundation
import LecternCore
import Observation

/// The largest clock step, in seconds, that still counts as ordinary playback. At 3× a 0.25 s tick moves 0.75 s; seeks and time jumps move more.
let quizPlaybackStep = 1.5

/// The checkpoint that ordinary playback reached in one clock step from `previous` to `now`, or nil.
/// It must be on, the step must move forward by at most `quizPlaybackStep`, and the checkpoint must not be finished. A nil `previous` (just after a seek) never triggers.
func crossedCheckpoint(
    in checkpoints: [QuizCheckpoint],
    from previous: Double?,
    to now: Double,
    finished: Set<String>,
    isOn: Bool
) -> QuizCheckpoint? {
    guard isOn, let previous, now > previous, now - previous <= quizPlaybackStep else { return nil }
    return checkpoints.first { previous < $0.time && $0.time <= now && !finished.contains($0.id) }
}

/// One lecture's quiz while it plays: which question is open, the draft answer, the graded attempts, and how each question ends.
@MainActor
@Observable
public final class QuizSession {
    /// Graded attempts that weren't sufficient before Show Answer is offered.
    public nonisolated static let triesBeforeReveal = 2

    /// The questions.
    public let quiz: LectureQuiz
    /// Whether questions pause playback. Turning it off while a question is open closes it as skipped.
    public var isOn: Bool {
        didSet {
            if !isOn, active != nil { skip() }
        }
    }
    /// The open question, or nil.
    public private(set) var active: QuizCheckpoint?
    /// What the viewer is typing.
    public var draft = ""
    /// The graded answers to the open question, in order.
    public private(set) var attempts: [QuizAttempt] = []
    /// The latest grader reply to the open question, or nil.
    public var feedback: QuizFeedback? { attempts.last?.feedback }
    /// Whether an answer is being graded.
    public var isGrading: Bool { gradingTask != nil }
    /// Whether the model answer and key points show.
    public private(set) var isRevealed = false
    /// Why the last grading failed, or nil.
    public private(set) var gradingError: String?
    /// Checkpoint ids that have ended, which never open again.
    public private(set) var finished: Set<String>

    /// The transcript the grader's excerpt comes from. The player keeps it current.
    @ObservationIgnored var transcript: [TranscriptSegment] = []
    /// Called after a question ends (passed, revealed, or skipped), so the player can resume.
    @ObservationIgnored var onEnd: (@MainActor () -> Void)?
    /// The clock for attempt and outcome times.
    @ObservationIgnored var now: () -> Date = { Date() }

    @ObservationIgnored private let grader: any QuizGrading
    @ObservationIgnored private let record: @MainActor (QuizOutcome) -> Void
    private var gradingTask: Task<Void, Never>?
    /// The answer whose grading failed, for Retry.
    @ObservationIgnored private var failedAnswer: String?

    /// Creates a session. `finished` checkpoints never open, and `record` is called once whenever a question ends.
    public init(
        quiz: LectureQuiz,
        grader: any QuizGrading,
        finished: Set<String>,
        isOn: Bool,
        record: @escaping @MainActor (QuizOutcome) -> Void
    ) {
        self.quiz = quiz
        self.grader = grader
        self.finished = finished
        self.isOn = isOn
        self.record = record
    }

    /// The open question's place, such as (3, 9), or nil.
    public var position: (number: Int, count: Int)? {
        guard let active, let index = quiz.checkpoints.firstIndex(where: { $0.id == active.id }) else { return nil }
        return (index + 1, quiz.checkpoints.count)
    }

    /// Whether the open question has a sufficient answer.
    public var isPassed: Bool { feedback?.verdict == .sufficient }

    /// Whether Check can send the draft: a question is open, nothing is grading, the draft isn't blank, and it isn't passed or revealed.
    public var canSubmit: Bool {
        active != nil && !isGrading && !isPassed && !isRevealed
            && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Whether Show Answer is offered: after `triesBeforeReveal` graded attempts that weren't sufficient.
    public var canReveal: Bool {
        active != nil && !isRevealed && !isPassed
            && attempts.filter { $0.feedback.verdict != .sufficient }.count >= Self.triesBeforeReveal
    }

    /// Whether Continue is offered: the latest answer is sufficient, or the answer was shown.
    public var canContinue: Bool { active != nil && (isPassed || isRevealed) }

    /// Opens a question with an empty draft. Does nothing while another is open.
    func open(_ checkpoint: QuizCheckpoint) {
        guard active == nil else { return }
        active = checkpoint
        draft = ""
        attempts = []
        isRevealed = false
        gradingError = nil
        failedAnswer = nil
    }

    /// Sends the draft to the grader. Blank answers are ignored.
    public func submit() {
        guard canSubmit else { return }
        grade(draft.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Grades the answer that failed again.
    public func retry() {
        guard let failedAnswer, active != nil, !isGrading else { return }
        grade(failedAnswer)
    }

    /// Stops grading in flight. The draft stays.
    public func cancelGrading() {
        gradingTask?.cancel()
        gradingTask = nil
    }

    /// Shows the model answer and key points, once allowed.
    public func reveal() {
        guard canReveal else { return }
        cancelGrading()
        isRevealed = true
    }

    /// Ends the open question as skipped.
    public func skip() {
        guard active != nil else { return }
        end(.skipped)
    }

    /// Continue: ends the open question as passed, or revealed when the answer was shown.
    public func proceed() {
        guard canContinue else { return }
        end(isPassed ? .passed : .revealed)
    }

    /// Closes the open question without ending it, so it opens again when playback reaches it.
    func closeForReplay() {
        cancelGrading()
        active = nil
    }

    private func grade(_ answer: String) {
        guard let checkpoint = active else { return }
        gradingError = nil
        failedAnswer = nil
        let excerpt = quizExcerpt(of: transcript, from: checkpoint.coversFrom, to: checkpoint.time + 5)
        let earlier = attempts
        let grader = grader
        gradingTask = Task { [weak self] in
            let result: Result<QuizFeedback, any Error>
            do {
                result = .success(try await grader.grade(answer, to: checkpoint, excerpt: excerpt, earlier: earlier))
            } catch {
                result = .failure(error)
            }
            guard !Task.isCancelled, let self, self.active?.id == checkpoint.id else { return }
            self.gradingTask = nil
            switch result {
            case .success(let feedback):
                self.attempts.append(QuizAttempt(answer: answer, feedback: feedback, at: self.now()))
            case .failure(let error):
                self.failedAnswer = answer
                self.gradingError = (error as? any LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    /// Records the outcome once, marks the checkpoint finished, and closes the question.
    private func end(_ result: QuizResult) {
        guard let checkpoint = active else { return }
        cancelGrading()
        active = nil
        finished.insert(checkpoint.id)
        record(QuizOutcome(
            recordingID: quiz.recordingID,
            checkpointID: checkpoint.id,
            question: checkpoint.question,
            attempts: attempts,
            result: result,
            at: now()
        ))
        onEnd?()
    }
}

#if DEBUG
/// A development grader that needs no Claude: eight or more words are sufficient, anything shorter is partial.
public struct DevelopmentQuizGrader: QuizGrading {
    /// Words a sufficient answer needs.
    public static let wordsNeeded = 8

    /// Creates the grader.
    public init() {}

    /// Grades by word count alone.
    public func grade(_ answer: String, to checkpoint: QuizCheckpoint, excerpt: String, earlier: [QuizAttempt]) async throws -> QuizFeedback {
        let words = answer.split(whereSeparator: \.isWhitespace).count
        if words >= Self.wordsNeeded {
            return QuizFeedback(verdict: .sufficient, feedback: "Good: that covers it. (Development grader: \(words) words.)")
        }
        return QuizFeedback(verdict: .partial, feedback: "Say a little more. (Development grader: \(words) of \(Self.wordsNeeded) words.)")
    }

    /// A stand-in quiz for a transcript: one question every 5 minutes of speech, each covering the 5 minutes before it.
    public static func sampleQuiz(recordingID: Int, transcript: [TranscriptSegment]) -> LectureQuiz {
        let last = transcript.last?.start ?? 0
        let times = stride(from: 300.0, through: last, by: 300.0)
        let checkpoints = times.enumerated().map { index, time in
            QuizCheckpoint(
                id: String(format: "q%02d", index + 1),
                time: time,
                coversFrom: time - 300,
                question: "In your own words, what was the main idea of the last few minutes?",
                keyPoints: ["The main idea of this part"],
                modelAnswer: "A development stand-in: any answer of eight or more words passes."
            )
        }
        return LectureQuiz(recordingID: recordingID, transcriptFingerprint: "development", model: "development", createdAt: Date(), checkpoints: checkpoints)
    }
}
#endif
