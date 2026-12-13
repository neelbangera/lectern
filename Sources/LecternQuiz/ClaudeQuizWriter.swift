import Foundation
import LecternCore

/// Writes a recording's checkpoints and questions with Claude, once per lecture, ahead of time.
public struct ClaudeQuizWriter: QuizWriting {
    /// Ten minutes: a long transcript and a careful model take a while.
    public static let defaultTimeout: TimeInterval = 600
    /// Slide text past this many characters is cut off.
    public static let slideTextLimit = 40_000

    private let runner: any ClaudeRunning
    private let model: ClaudeModel
    private let effort: ClaudeEffort
    private let timeout: TimeInterval
    private let now: @Sendable () -> Date

    /// Creates a writer that calls `runner` with `model` thinking at `effort`.
    public init(
        runner: any ClaudeRunning = ClaudeCodeRunner(),
        model: ClaudeModel = .defaultWriting,
        effort: ClaudeEffort = .defaultWriting,
        timeout: TimeInterval = ClaudeQuizWriter.defaultTimeout,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.runner = runner
        self.model = model
        self.effort = effort
        self.timeout = timeout
        self.now = now
    }

    /// Asks Claude for checkpoints, then cleans them up with `QuizNormalizer`.
    public func writeQuiz(for request: QuizRequest) async throws -> LectureQuiz {
        let call = ClaudeCall(
            prompt: Self.prompt(for: request),
            systemPrompt: Self.systemPrompt,
            schema: Self.schema,
            model: model,
            effort: effort,
            timeout: timeout
        )
        let reply = try await runner.run(call)
        guard let drafts = try? JSONDecoder().decode(Reply.self, from: reply).checkpoints else {
            throw ClaudeError.unreadableReply
        }
        return LectureQuiz(
            recordingID: request.recordingID,
            transcriptFingerprint: LectureQuiz.fingerprint(of: request.transcript),
            model: model.cliAlias,
            createdAt: now(),
            checkpoints: QuizNormalizer.normalize(drafts, transcript: request.transcript, slideTimes: request.slideTimes)
        )
    }

    private struct Reply: Decodable {
        var checkpoints: [CheckpointDraft]
    }

    /// The prompt for one lecture: its length, slide changes, slide text (capped), and timed transcript.
    public static func prompt(for request: QuizRequest) -> String {
        let length = QuizNormalizer.recordingLength(transcript: request.transcript, slideTimes: request.slideTimes)
        var parts = [
            "Lecture: \(request.title)",
            "Recording length: \(seconds(length)) seconds",
        ]
        if request.kind == .discussion {
            parts.append(discussionRules)
        }

        let slides = request.slideTimes.sorted { $0.seconds < $1.seconds }
        if slides.isEmpty {
            parts.append("Slide changes: none known.")
        } else {
            parts.append("Slide changes (slide number at seconds):\n"
                + slides.map { "slide \($0.number) at \(seconds($0.seconds))" }.joined(separator: "\n"))
        }

        if let text = request.slideText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            let capped = text.count > slideTextLimit
                ? String(text.prefix(slideTextLimit)) + "\n[slide text cut off]"
                : text
            parts.append("Slide text:\n\(capped)")
        }

        parts.append("Transcript, one line per segment as [seconds] text:\n"
            + request.transcript.map { "[\(seconds($0.start))] \($0.text)" }.joined(separator: "\n"))
        parts.append("Write the checkpoints for this lecture.")
        return parts.joined(separator: "\n\n")
    }

    /// Added to the prompt for a discussion section, where these rules replace the spacing rules.
    static let discussionRules = """
    This recording is a discussion section, not a lecture: mostly worked problems, practice questions, and \
    review that apply ideas from the lectures. For it, these rules replace the spacing rules:
    - Stop once per whole worked problem or review topic, right after its answer is reached. Never stop partway \
    through a problem. Expect about one stop every 8 to 12 minutes; a long problem can run longer. Fewer, deeper \
    questions beat many shallow ones.
    - Ask the student to redo the step the problem hinged on, explain why the method works, or apply it to a \
    slightly changed version of the problem, so the lecture idea underneath sticks. Put any numbers or setup the \
    question needs in the question itself.
    - No stops for project, homework, or exam logistics.
    """

    /// Seconds with one decimal, such as `312.5`.
    static func seconds(_ value: Double) -> String {
        String(format: "%.1f", value)
    }

    /// The rules for choosing where to pause and what to ask.
    public static let systemPrompt = """
    You write recall questions for a student rewatching a recorded university lecture. While the video plays, \
    it pauses at each checkpoint you choose and asks your question about the idea that just ended. The student \
    types a free-response answer, which is graded against your key points.

    You get the lecture's slide-change times, sometimes the slide text, and the timed transcript. Reply only \
    with the JSON the schema asks for.

    Where to stop:
    - Pause only at a natural break: the end of a slide, a worked example, or a topic, so the student recalls \
    one whole idea. Never pause mid-thought or mid-example.
    - Slide changes are the strongest sign that an idea ended. Also use pauses between transcript lines and \
    wording that closes or opens a part, like "so", "next", "moving on", or "any questions".
    - Set `time` to the seconds where the idea ends, normally the slide change or the end of the closing sentence.

    Spacing:
    - Aim for a stop about every 5 minutes. Keep 4 to 8 minutes between stops.
    - No stop inside the chatter before class starts, during a break, or in filler such as setup and logistics. \
    Count the spacing from where the teaching starts.
    - The last stop can sit near the end of the recording and cover the last idea.

    The questions:
    - Free response, answerable from this lecture alone, about the idea since the previous stop.
    - Ask the student to explain, compare, apply, or say why or how something works.
    - No yes/no questions. No trivia about what the instructor said, joked about, or announced.
    - Pitch each question so a good answer takes 1 to 3 sentences.
    - If an idea lives mostly on the whiteboard or in a visual the transcript doesn't capture, either ask only \
    about what is spoken, or skip that stop.

    For each question also give:
    - `keyPoints`: 2 to 4 short statements a sufficient answer must contain, each naming the mechanism or reason, \
    not just a term.
    - `modelAnswer`: a 1 to 3 sentence answer that covers every key point.
    """

    /// The JSON schema for the reply.
    public static let schema = """
    {"type":"object","properties":{"checkpoints":{"type":"array","items":{"type":"object","properties":{\
    "time":{"type":"number","description":"Seconds into the recording where playback pauses"},\
    "question":{"type":"string"},\
    "keyPoints":{"type":"array","items":{"type":"string"},"minItems":2,"maxItems":4},\
    "modelAnswer":{"type":"string"}},\
    "required":["time","question","keyPoints","modelAnswer"],"additionalProperties":false}}},\
    "required":["checkpoints"],"additionalProperties":false}
    """
}
