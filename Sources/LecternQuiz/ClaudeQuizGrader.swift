import Foundation
import LecternCore

/// Grades a free-response answer live with Claude, hinting at what's missing without giving it away.
public struct ClaudeQuizGrader: QuizGrading {
    /// Ninety seconds.
    public static let defaultTimeout: TimeInterval = 90

    private let runner: any ClaudeRunning
    private let model: ClaudeModel
    private let effort: ClaudeEffort
    private let timeout: TimeInterval

    /// Creates a grader that calls `runner` with `model` thinking at `effort`.
    public init(
        runner: any ClaudeRunning = ClaudeCodeRunner(),
        model: ClaudeModel = .defaultGrading,
        effort: ClaudeEffort = .defaultGrading,
        timeout: TimeInterval = ClaudeQuizGrader.defaultTimeout
    ) {
        self.runner = runner
        self.model = model
        self.effort = effort
        self.timeout = timeout
    }

    /// Grades `answer` against the checkpoint's key points and the transcript excerpt.
    public func grade(_ answer: String, to checkpoint: QuizCheckpoint, excerpt: String, earlier: [QuizAttempt]) async throws -> QuizFeedback {
        let call = ClaudeCall(
            prompt: Self.prompt(answer: answer, checkpoint: checkpoint, excerpt: excerpt, earlier: earlier),
            systemPrompt: Self.systemPrompt,
            schema: Self.schema,
            model: model,
            effort: effort,
            timeout: timeout
        )
        let reply = try await runner.run(call)
        guard let feedback = try? JSONDecoder().decode(QuizFeedback.self, from: reply) else {
            throw ClaudeError.unreadableReply
        }
        let text = feedback.feedback.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ClaudeError.unreadableReply }
        return QuizFeedback(verdict: feedback.verdict, feedback: text)
    }

    /// The prompt for one answer: the question, key points, reference answer, excerpt, earlier tries, and the new answer.
    public static func prompt(answer: String, checkpoint: QuizCheckpoint, excerpt: String, earlier: [QuizAttempt]) -> String {
        var parts = [
            "Question:\n\(checkpoint.question)",
            "Key points a sufficient answer must contain (private, never quote them):\n"
                + checkpoint.keyPoints.map { "- \($0)" }.joined(separator: "\n"),
            "Reference answer (private, never quote it):\n\(checkpoint.modelAnswer)",
            "Lecture transcript this question covers:\n\(excerpt.isEmpty ? "(not available)" : excerpt)",
        ]
        if !earlier.isEmpty {
            let tries = earlier.enumerated().map { index, attempt in
                "Try \(index + 1) answer:\n\(attempt.answer)\nYour verdict: \(attempt.feedback.verdict.rawValue)\nYour feedback: \(attempt.feedback.feedback)"
            }
            parts.append("The student's earlier tries at this question:\n\n" + tries.joined(separator: "\n\n"))
        }
        parts.append("This is try \(earlier.count + 1). The student's answer:\n\(answer)")
        parts.append("Grade this answer.")
        return parts.joined(separator: "\n\n")
    }

    /// The grading rules.
    public static let systemPrompt = """
    You grade a student's free-response answer to a recall question about a lecture they are rewatching. \
    Reply only with the JSON the schema asks for: a verdict and feedback for the student.

    What counts:
    - The key points and the transcript excerpt are the ground truth.
    - Paraphrase is fine. Wording doesn't matter; understanding does.
    - The answer must contain the mechanism or reason each key point states, not just a related term or name.
    - Don't penalize correct knowledge beyond the lecture.
    - sufficient: every key point is there in substance. partial: on the right track, but something essential \
    is missing or wrong. incorrect: wrong or unrelated.

    When the verdict is partial or incorrect:
    - First say briefly what is right, if anything.
    - Then point at what's missing with a hint or a guiding question that makes the student think.
    - NEVER state the missing key point, the reference answer, or any part of the answer the student hasn't given. \
    Don't name the missing mechanism, term, or reason, and don't phrase the answer as a question they only need \
    to confirm. The student must produce it themselves. If you're unsure whether a hint gives it away, make it vaguer.

    Hints across tries:
    - Read the earlier tries and your earlier feedback. Don't repeat a hint you already gave.
    - Make each new hint a little more specific than the last: point to the part of the lecture, then to the \
    kind of thing that is missing, but still never the answer itself.

    When the verdict is sufficient:
    - Confirm it in one sentence, and briefly add any nuance from the key points the answer missed.

    Format:
    - At most about 3 sentences, plain text, no Markdown or lists.
    - Speak to the student as "you".
    """

    /// The JSON schema for the reply.
    public static let schema = """
    {"type":"object","properties":{\
    "verdict":{"type":"string","enum":["sufficient","partial","incorrect"]},\
    "feedback":{"type":"string"}},\
    "required":["verdict","feedback"],"additionalProperties":false}
    """
}
