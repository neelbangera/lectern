import Foundation
import LecternCore
import LecternQuiz
@testable import LecternApp

/// A made-up transcript: one invented line every 10 s up to `length` seconds.
func fakeQuizTranscript(length: Double = 600) -> [TranscriptSegment] {
    stride(from: 0.0, to: length, by: 10).map {
        TranscriptSegment(start: $0, end: $0 + 10, text: "Made-up line at \(Int($0)) seconds.", source: .leccap)
    }
}

/// A one-question quiz for a recording, from `fingerprint` (the given transcript's by default).
func fakeQuiz(recordingID: Int = 7, transcript: [TranscriptSegment] = fakeQuizTranscript(), fingerprint: String? = nil, model: String = "fake") -> LectureQuiz {
    LectureQuiz(
        recordingID: recordingID,
        transcriptFingerprint: fingerprint ?? LectureQuiz.fingerprint(of: transcript),
        model: model,
        createdAt: Date(timeIntervalSince1970: 0),
        checkpoints: [
            QuizCheckpoint(id: "q01", time: 300, coversFrom: 0, question: "Fake question?", keyPoints: ["fake"], modelAnswer: "Fake."),
            QuizCheckpoint(id: "q02", time: 590, coversFrom: 300, question: "Another fake?", keyPoints: ["fake"], modelAnswer: "Fake."),
        ]
    )
}

/// A request for `fakeQuizTranscript`.
func fakeQuizRequest(recordingID: Int = 7, transcript: [TranscriptSegment] = fakeQuizTranscript()) -> QuizRequest {
    QuizRequest(recordingID: recordingID, title: "FAKE 101 · Lecture 01", transcript: transcript, slideTimes: [])
}

/// Grades everything sufficient.
struct PassingQuizGrader: QuizGrading {
    func grade(_ answer: String, to checkpoint: QuizCheckpoint, excerpt: String, earlier: [QuizAttempt]) async throws -> QuizFeedback {
        QuizFeedback(verdict: .sufficient, feedback: "fine")
    }
}

/// A quiz store in memory.
actor FakeQuizStore: QuizStoring {
    private(set) var quizzes: [Int: LectureQuiz] = [:]
    private(set) var outcomes: [QuizOutcome] = []
    private(set) var saves = 0
    var finished: Set<String> = []

    init(quizzes: [LectureQuiz] = [], finished: Set<String> = []) {
        self.quizzes = Dictionary(quizzes.map { ($0.recordingID, $0) }, uniquingKeysWith: { _, last in last })
        self.finished = finished
    }

    func quiz(for recordingID: Int) -> LectureQuiz? { quizzes[recordingID] }

    func save(_ quiz: LectureQuiz) {
        saves += 1
        quizzes[quiz.recordingID] = quiz
    }

    func record(_ outcome: QuizOutcome) { outcomes.append(outcome) }

    func finishedCheckpoints(in quiz: LectureQuiz) -> Set<String> { finished }
}

/// Counts writes and the models and efforts they used. Each write waits `delay`, then returns `fakeQuiz` for the request, or throws `error`.
final class FakeQuizWriterLog: @unchecked Sendable {
    private let lock = NSLock()
    private var _choices: [ClaudeChoice] = []
    private var _cancelled = 0

    var choices: [ClaudeChoice] { lock.withLock { _choices } }
    var models: [ClaudeModel] { choices.map(\.model) }
    var writes: Int { choices.count }
    var cancelled: Int { lock.withLock { _cancelled } }

    func started(_ choice: ClaudeChoice) { lock.withLock { _choices.append(choice) } }
    func wasCancelled() { lock.withLock { _cancelled += 1 } }
}

struct FakeQuizWriter: QuizWriting {
    let choice: ClaudeChoice
    let log: FakeQuizWriterLog
    var delay: Duration = .zero
    var error: ClaudeError?

    func writeQuiz(for request: QuizRequest) async throws -> LectureQuiz {
        log.started(choice)
        do {
            try await Task.sleep(for: delay)
        } catch {
            log.wasCancelled()
            throw error
        }
        if let error { throw error }
        return fakeQuiz(recordingID: request.recordingID, transcript: request.transcript, model: choice.model.cliAlias)
    }
}

/// A `QuizService` on a fake store and writer, with the question model and effort read from `defaults`.
func fakeQuizService(
    store: FakeQuizStore = FakeQuizStore(),
    log: FakeQuizWriterLog = FakeQuizWriterLog(),
    defaults: UserDefaults,
    delay: Duration = .zero,
    error: ClaudeError? = nil
) -> QuizService {
    QuizService(
        store: store,
        grader: PassingQuizGrader(),
        writing: QuizSettings.writingReader(defaults),
        writer: { FakeQuizWriter(choice: $0, log: log, delay: delay, error: error) }
    )
}

/// A quiz provider that counts calls and returns a fixed quiz, for tests of the app model. Never writes.
actor FakeQuizzes: QuizProviding {
    nonisolated let grader: any QuizGrading = PassingQuizGrader()
    private let quiz: LectureQuiz?
    private(set) var calls = 0

    init(quiz: LectureQuiz? = nil) {
        self.quiz = quiz
    }

    func cachedQuiz(recordingID: Int, transcript: [TranscriptSegment]) -> LectureQuiz? {
        calls += 1
        return quiz
    }

    func quiz(for request: QuizRequest) -> LectureQuiz? {
        calls += 1
        return quiz
    }

    func finishedCheckpoints(in quiz: LectureQuiz) -> Set<String> {
        calls += 1
        return []
    }

    func record(_ outcome: QuizOutcome) {
        calls += 1
    }
}
