import Foundation
import LecternCore
import LecternQuiz

/// Where the player gets a lecture's questions, the grader, and the outcome log. The app's is `QuizService`; tests use fakes.
protocol QuizProviding: Sendable {
    /// Grades answers with the model and effort Settings name at the time.
    var grader: any QuizGrading { get }
    /// The saved quiz for a recording when it came from this transcript, or nil. Never writes.
    func cachedQuiz(recordingID: Int, transcript: [TranscriptSegment]) async -> LectureQuiz?
    /// The saved quiz when its fingerprint matches, or else a new one written and saved. Nil for a transcript too short to quiz.
    func quiz(for request: QuizRequest) async throws -> LectureQuiz?
    /// Checkpoint ids already passed or revealed.
    func finishedCheckpoints(in quiz: LectureQuiz) async -> Set<String>
    /// Appends an outcome to the log. A failed write is dropped.
    func record(_ outcome: QuizOutcome) async
}

/// The quiz store's calls the service makes. `QuizStore` is the real one; tests use fakes.
protocol QuizStoring: Sendable {
    func quiz(for recordingID: Int) async -> LectureQuiz?
    func save(_ quiz: LectureQuiz) async throws
    func record(_ outcome: QuizOutcome) async throws
    func finishedCheckpoints(in quiz: LectureQuiz) async -> Set<String>
}

extension QuizStore: QuizStoring {}

/// The app's lecture quizzes: cached in a `QuizStore`, written with the question model and effort Settings name when the transcript changed, once per recording even when two callers ask at the same time.
actor QuizService: QuizProviding {
    /// Transcripts that end before this many seconds get no questions.
    static let minimumLength: TimeInterval = 240

    nonisolated let grader: any QuizGrading
    private let store: any QuizStoring
    private let writing: @Sendable () -> ClaudeChoice
    private let writer: @Sendable (ClaudeChoice) -> any QuizWriting

    /// One write in flight and how many callers wait for it. It's cancelled when the last one leaves.
    private struct Write {
        let id: UUID
        let task: Task<LectureQuiz, any Error>
        var waiters: Int
    }

    private struct WriteKey: Hashable {
        let recordingID: Int
        let fingerprint: String
    }

    private var writes: [WriteKey: Write] = [:]

    /// Creates a service. `writer` makes a writer for the model and effort `writing` names when a write starts.
    init(
        store: any QuizStoring,
        grader: any QuizGrading,
        writing: @escaping @Sendable () -> ClaudeChoice,
        writer: @escaping @Sendable (ClaudeChoice) -> any QuizWriting
    ) {
        self.store = store
        self.grader = grader
        self.writing = writing
        self.writer = writer
    }

    /// The real service: quizzes in `folder`, Claude Code for writing and grading, and the models and efforts from `defaults`.
    static func live(folder: URL, defaults: UserDefaults) -> QuizService {
        let runner = ClaudeCodeRunner()
        return QuizService(
            store: QuizStore(folder: folder),
            grader: SettingsQuizGrader(
                choice: QuizSettings.gradingReader(defaults),
                makeGrader: { ClaudeQuizGrader(runner: runner, model: $0.model, effort: $0.effort) }
            ),
            writing: QuizSettings.writingReader(defaults),
            writer: { ClaudeQuizWriter(runner: runner, model: $0.model, effort: $0.effort) }
        )
    }

    /// Whether a transcript runs long enough to quiz: about 4 minutes. An empty one never does.
    static func isLongEnough(_ transcript: [TranscriptSegment]) -> Bool {
        (transcript.map { $0.end ?? $0.start }.max() ?? 0) >= minimumLength
    }

    func cachedQuiz(recordingID: Int, transcript: [TranscriptSegment]) async -> LectureQuiz? {
        guard let quiz = await store.quiz(for: recordingID),
              quiz.transcriptFingerprint == LectureQuiz.fingerprint(of: transcript) else { return nil }
        return quiz
    }

    func quiz(for request: QuizRequest) async throws -> LectureQuiz? {
        guard Self.isLongEnough(request.transcript) else { return nil }
        let key = WriteKey(recordingID: request.recordingID, fingerprint: LectureQuiz.fingerprint(of: request.transcript))
        if writes[key] == nil, let cached = await cachedQuiz(recordingID: request.recordingID, transcript: request.transcript) {
            return cached
        }
        // Checked again after the await: another caller may have started the write meanwhile.
        let write: Write
        if var existing = writes[key] {
            existing.waiters += 1
            writes[key] = existing
            write = existing
        } else {
            let store = store
            let writer = writer(writing())
            write = Write(
                id: UUID(),
                task: Task {
                    let quiz = try await writer.writeQuiz(for: request)
                    try await store.save(quiz)
                    return quiz
                },
                waiters: 1
            )
            writes[key] = write
        }
        return try await withTaskCancellationHandler {
            let result = await write.task.result
            finished(key, id: write.id)
            return try result.get()
        } onCancel: {
            Task { await self.leave(key, id: write.id) }
        }
    }

    func finishedCheckpoints(in quiz: LectureQuiz) async -> Set<String> {
        await store.finishedCheckpoints(in: quiz)
    }

    func record(_ outcome: QuizOutcome) async {
        try? await store.record(outcome)
    }

    /// Forgets a write that ended, so the next request reads the store.
    private func finished(_ key: WriteKey, id: UUID) {
        if writes[key]?.id == id { writes[key] = nil }
    }

    /// One caller stopped waiting. When none are left, the write is cancelled, which stops Claude Code.
    private func leave(_ key: WriteKey, id: UUID) {
        guard var write = writes[key], write.id == id else { return }
        write.waiters -= 1
        if write.waiters > 0 {
            writes[key] = write
        } else {
            write.task.cancel()
            writes[key] = nil
        }
    }
}
