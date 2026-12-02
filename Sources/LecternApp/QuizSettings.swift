import Foundation
import LecternCore
import LecternQuiz

/// The lecture quiz's settings in UserDefaults: whether to pause for questions, and which Claude models grade answers and write questions.
enum QuizSettings {
    /// Whether playback pauses for questions. On by default.
    static let enabledKey = "quizEnabled"
    /// The `ClaudeModel` raw value that grades answers.
    static let gradingModelKey = "quizGradingModel"
    /// The `ClaudeModel` raw value that writes questions.
    static let writingModelKey = "quizWritingModel"

    /// Whether Pause for questions is on.
    static func isEnabled(_ defaults: UserDefaults) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? true
    }

    /// The grading model, Sonnet unless the owner picked another.
    static func gradingModel(_ defaults: UserDefaults) -> ClaudeModel {
        defaults.string(forKey: gradingModelKey).flatMap(ClaudeModel.init(rawValue:)) ?? .defaultGrading
    }

    /// The question model, Opus unless the owner picked another.
    static func writingModel(_ defaults: UserDefaults) -> ClaudeModel {
        defaults.string(forKey: writingModelKey).flatMap(ClaudeModel.init(rawValue:)) ?? .defaultWriting
    }

    /// Reads the grading model from `defaults` each time it's called, from any task.
    static func gradingModelReader(_ defaults: UserDefaults) -> @Sendable () -> ClaudeModel {
        let box = DefaultsBox(defaults: defaults)
        return { gradingModel(box.defaults) }
    }

    /// Reads the question model from `defaults` each time it's called, from any task.
    static func writingModelReader(_ defaults: UserDefaults) -> @Sendable () -> ClaudeModel {
        let box = DefaultsBox(defaults: defaults)
        return { writingModel(box.defaults) }
    }

    /// UserDefaults is documented as thread-safe, but the SDK doesn't mark it Sendable.
    private struct DefaultsBox: @unchecked Sendable {
        let defaults: UserDefaults
    }
}

/// Grades with whichever model Settings names at the moment an answer is sent, so a change applies to the next answer, even in an open lecture.
struct SettingsQuizGrader: QuizGrading {
    /// Reads the grading model now.
    let model: @Sendable () -> ClaudeModel
    /// Makes a grader for a model.
    let makeGrader: @Sendable (ClaudeModel) -> any QuizGrading

    /// Grades with a grader for the model chosen right now.
    func grade(_ answer: String, to checkpoint: QuizCheckpoint, excerpt: String, earlier: [QuizAttempt]) async throws -> QuizFeedback {
        try await makeGrader(model()).grade(answer, to: checkpoint, excerpt: excerpt, earlier: earlier)
    }
}

/// Settings' "Check Claude Code" button: finds the CLI, then sends a tiny call with Haiku.
enum ClaudeCodeCheck {
    /// Shown when the check passes.
    static let passed = "Claude Code works."

    /// Runs the check and returns whether it passed, with the text to show. Failures show the fixed `ClaudeError` text.
    static func run(
        runner: any ClaudeRunning = ClaudeCodeRunner(),
        isInstalled: () -> Bool = { ClaudeCodeRunner.locate(environment: ProcessInfo.processInfo.environment) != nil }
    ) async -> (ok: Bool, message: String) {
        guard isInstalled() else { return (false, UserMessage.text(for: ClaudeError.notInstalled)) }
        let call = ClaudeCall(
            prompt: "Reply with ok set to true.",
            systemPrompt: "You check that a connection works. Reply only with the JSON the schema asks for.",
            schema: #"{"type":"object","properties":{"ok":{"type":"boolean"}},"required":["ok"],"additionalProperties":false}"#,
            model: .haiku,
            effort: .low,
            timeout: 60
        )
        do {
            _ = try await runner.run(call)
            return (true, passed)
        } catch {
            return (false, UserMessage.text(for: error))
        }
    }
}
