import Foundation
import LecternCore
import LecternQuiz

/// The lecture quiz's settings in UserDefaults: whether to pause for questions, and which Claude model grades answers and writes questions, and how hard each thinks.
enum QuizSettings {
    /// Whether playback pauses for questions. On by default.
    static let enabledKey = "quizEnabled"
    /// The `ClaudeModel` raw value that grades answers.
    static let gradingModelKey = "quizGradingModel"
    /// The `ClaudeEffort` raw value for grading.
    static let gradingEffortKey = "quizGradingEffort"
    /// The `ClaudeModel` raw value that writes questions.
    static let writingModelKey = "quizWritingModel"
    /// The `ClaudeEffort` raw value for writing questions.
    static let writingEffortKey = "quizWritingEffort"

    /// Whether Pause for questions is on.
    static func isEnabled(_ defaults: UserDefaults) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? true
    }

    /// The grading model and effort: Sonnet at low effort unless the owner picked otherwise.
    static func grading(_ defaults: UserDefaults) -> ClaudeChoice {
        ClaudeChoice(
            model: stored(ClaudeModel.self, gradingModelKey, defaults) ?? .defaultGrading,
            effort: stored(ClaudeEffort.self, gradingEffortKey, defaults) ?? .defaultGrading
        )
    }

    /// The question model and effort: Opus at high effort unless the owner picked otherwise.
    static func writing(_ defaults: UserDefaults) -> ClaudeChoice {
        ClaudeChoice(
            model: stored(ClaudeModel.self, writingModelKey, defaults) ?? .defaultWriting,
            effort: stored(ClaudeEffort.self, writingEffortKey, defaults) ?? .defaultWriting
        )
    }

    /// Reads the grading choice from `defaults` each time it's called, from any task.
    static func gradingReader(_ defaults: UserDefaults) -> @Sendable () -> ClaudeChoice {
        let box = DefaultsBox(defaults: defaults)
        return { grading(box.defaults) }
    }

    /// Reads the question choice from `defaults` each time it's called, from any task.
    static func writingReader(_ defaults: UserDefaults) -> @Sendable () -> ClaudeChoice {
        let box = DefaultsBox(defaults: defaults)
        return { writing(box.defaults) }
    }

    /// A stored raw value, or nil when it's missing or no longer a case.
    private static func stored<Value: RawRepresentable<String>>(_ type: Value.Type, _ key: String, _ defaults: UserDefaults) -> Value? {
        defaults.string(forKey: key).flatMap(Value.init(rawValue:))
    }

    /// UserDefaults is documented as thread-safe, but the SDK doesn't mark it Sendable.
    private struct DefaultsBox: @unchecked Sendable {
        let defaults: UserDefaults
    }
}

/// Grades with whichever model and effort Settings names at the moment an answer is sent, so a change applies to the next answer, even in an open lecture.
struct SettingsQuizGrader: QuizGrading {
    /// Reads the grading model and effort now.
    let choice: @Sendable () -> ClaudeChoice
    /// Makes a grader for a model and effort.
    let makeGrader: @Sendable (ClaudeChoice) -> any QuizGrading

    /// Grades with a grader for the choice made right now.
    func grade(_ answer: String, to checkpoint: QuizCheckpoint, excerpt: String, earlier: [QuizAttempt]) async throws -> QuizFeedback {
        try await makeGrader(choice()).grade(answer, to: checkpoint, excerpt: excerpt, earlier: earlier)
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
