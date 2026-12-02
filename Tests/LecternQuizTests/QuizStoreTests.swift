import Foundation
import LecternCore
import Testing
@testable import LecternQuiz

@Suite("Quiz store")
struct QuizStoreTests {
    private func quiz(questions: [String] = ["Explain one.", "Explain two."]) -> LectureQuiz {
        LectureQuiz(
            recordingID: 7,
            transcriptFingerprint: "abc",
            model: "opus",
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            checkpoints: questions.enumerated().map { index, question in
                QuizCheckpoint(
                    id: String(format: "q%02d", index + 1), time: Double(300 * (index + 1)), coversFrom: Double(300 * index),
                    question: question, keyPoints: ["a", "b"], modelAnswer: "Made up."
                )
            }
        )
    }

    private func outcome(_ id: String, _ question: String, _ result: QuizResult, recording: Int = 7, at seconds: Double = 0) -> QuizOutcome {
        QuizOutcome(recordingID: recording, checkpointID: id, question: question, attempts: [], result: result,
                    at: Date(timeIntervalSince1970: 1_800_000_000 + seconds))
    }

    @Test("saves and loads a quiz per recording")
    func roundTrip() async throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = QuizStore(folder: folder.appending(path: "quizzes"))

        #expect(await store.quiz(for: 7) == nil)
        try await store.save(quiz())
        #expect(await store.quiz(for: 7) == quiz())
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "quizzes/7.json").path))

        var replaced = quiz()
        replaced.model = "haiku"
        try await store.save(replaced)
        #expect(await store.quiz(for: 7)?.model == "haiku")

        try Data("not json".utf8).write(to: folder.appending(path: "quizzes/8.json"))
        #expect(await store.quiz(for: 8) == nil)
    }

    @Test("appends outcomes in order and skips unreadable lines")
    func outcomesLog() async throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = QuizStore(folder: folder)

        let first = outcome("q01", "Explain one.", .skipped, at: 1)
        let second = outcome("q01", "Explain one.", .passed, at: 2)
        let other = outcome("q01", "Elsewhere.", .passed, recording: 9, at: 3)
        try await store.record(first)
        try await store.record(second)
        let log = folder.appending(path: "outcomes.jsonl")
        let handle = try FileHandle(forWritingTo: log)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("garbage\n".utf8))
        try handle.close()
        try await store.record(other)

        #expect(await store.outcomes() == [first, second, other])
        #expect(await store.outcomes(for: 7) == [first, second])
        let lines = try String(contentsOf: log, encoding: .utf8).split(separator: "\n")
        #expect(lines.count == 4)
    }

    @Test("a checkpoint is finished when its latest outcome is passed or revealed for the same question")
    func finished() async throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = QuizStore(folder: folder)
        #expect(await store.finishedCheckpoints(in: quiz()).isEmpty)

        try await store.record(outcome("q01", "Explain one.", .passed))
        try await store.record(outcome("q02", "Explain two.", .revealed))
        #expect(await store.finishedCheckpoints(in: quiz()) == ["q01", "q02"])

        // A later skip brings the question back.
        try await store.record(outcome("q02", "Explain two.", .skipped))
        #expect(await store.finishedCheckpoints(in: quiz()) == ["q01"])

        // A regenerated quiz with a new question under the same id doesn't inherit the mark.
        #expect(await store.finishedCheckpoints(in: quiz(questions: ["A new question.", "Explain two."])).isEmpty)

        // Outcomes for another recording don't count.
        try await store.record(outcome("q02", "Explain two.", .passed, recording: 8))
        #expect(await store.finishedCheckpoints(in: quiz()) == ["q01"])
    }
}
