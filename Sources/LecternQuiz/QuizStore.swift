import Foundation
import LecternCore

/// Saved quizzes and the outcome log, in one folder: `<recordingID>.json` per quiz and `outcomes.jsonl`.
public actor QuizStore {
    private let folder: URL
    private let encoder: JSONEncoder
    private let prettyEncoder: JSONEncoder
    private let decoder: JSONDecoder

    /// Creates a store in `folder` (the app passes `Application Support/Lectern/quizzes`). The folder is created on first write.
    public init(folder: URL) {
        self.folder = folder
        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        prettyEncoder = JSONEncoder()
        prettyEncoder.dateEncodingStrategy = .iso8601
        prettyEncoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    private var outcomesFile: URL { folder.appending(path: "outcomes.jsonl") }

    private func quizFile(_ recordingID: Int) -> URL { folder.appending(path: "\(recordingID).json") }

    /// The saved quiz for a recording, or nil when there is none or it can't be read.
    public func quiz(for recordingID: Int) -> LectureQuiz? {
        guard let data = try? Data(contentsOf: quizFile(recordingID)) else { return nil }
        return try? decoder.decode(LectureQuiz.self, from: data)
    }

    /// Saves a quiz atomically, replacing any earlier one for the same recording.
    public func save(_ quiz: LectureQuiz) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try prettyEncoder.encode(quiz).write(to: quizFile(quiz.recordingID), options: .atomic)
    }

    /// Appends one outcome to `outcomes.jsonl`.
    public func record(_ outcome: QuizOutcome) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var line = try encoder.encode(outcome)
        line.append(0x0A)
        if !FileManager.default.fileExists(atPath: outcomesFile.path) {
            FileManager.default.createFile(atPath: outcomesFile.path, contents: nil)
        }
        let handle = try FileHandle(forWritingTo: outcomesFile)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: line)
    }

    /// Every logged outcome, oldest first, optionally for one recording. Unreadable lines are skipped.
    public func outcomes(for recordingID: Int? = nil) -> [QuizOutcome] {
        guard let data = try? Data(contentsOf: outcomesFile) else { return [] }
        return data.split(separator: 0x0A).compactMap { line in
            guard let outcome = try? decoder.decode(QuizOutcome.self, from: Data(line)) else { return nil }
            if let recordingID, outcome.recordingID != recordingID { return nil }
            return outcome
        }
    }

    /// Checkpoint ids whose latest outcome is passed or revealed for the same question text. Skipped questions, and ones whose question changed, come back.
    public func finishedCheckpoints(in quiz: LectureQuiz) -> Set<String> {
        var latest: [String: QuizOutcome] = [:]
        for outcome in outcomes(for: quiz.recordingID) {
            latest[outcome.checkpointID] = outcome
        }
        return Set(quiz.checkpoints.compactMap { checkpoint in
            guard let outcome = latest[checkpoint.id],
                  outcome.result == .passed || outcome.result == .revealed,
                  outcome.question == checkpoint.question else { return nil }
            return checkpoint.id
        })
    }
}
