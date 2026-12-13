import Foundation
import LecternCore
import Testing
@testable import LecternQuiz

@Suite("Claude quiz writer")
struct ClaudeQuizWriterTests {
    private func request(slideText: String? = nil) -> QuizRequest {
        QuizRequest(
            recordingID: 42,
            title: "Made-up Course · Lecture 01 · Invented Topic",
            transcript: [
                TranscriptSegment(start: 0, end: 4.25, text: "Welcome to a made-up lecture.", source: .leccap),
                TranscriptSegment(start: 12.34, end: 20, text: "Here is an invented idea.", source: .leccap),
            ],
            slideTimes: [SlideTime(number: 2, seconds: 200.5), SlideTime(number: 1, seconds: 0)],
            slideText: slideText
        )
    }

    @Test("the prompt lists slide changes in order and timed transcript lines with one decimal")
    func prompt() {
        let prompt = ClaudeQuizWriter.prompt(for: request(slideText: "Slide one words"))
        #expect(prompt.contains("Lecture: Made-up Course · Lecture 01 · Invented Topic"))
        #expect(prompt.contains("Recording length: 200.5 seconds"))
        #expect(prompt.contains("slide 1 at 0.0\nslide 2 at 200.5"))
        #expect(prompt.contains("Slide text:\nSlide one words"))
        #expect(prompt.contains("[0.0] Welcome to a made-up lecture.\n[12.3] Here is an invented idea."))
    }

    @Test("a discussion's prompt carries the discussion rules; a lecture's doesn't")
    func discussionRules() {
        var discussion = request()
        discussion.kind = .discussion
        #expect(ClaudeQuizWriter.prompt(for: discussion).contains(ClaudeQuizWriter.discussionRules))
        #expect(!ClaudeQuizWriter.prompt(for: request()).contains("discussion section"))
    }

    @Test("slide text is capped, and left out when absent")
    func slideTextCap() {
        let long = String(repeating: "a", count: ClaudeQuizWriter.slideTextLimit) + String(repeating: "Z", count: 10_000)
        let prompt = ClaudeQuizWriter.prompt(for: request(slideText: long))
        #expect(prompt.contains("[slide text cut off]"))
        #expect(!prompt.contains("Z"))
        #expect(prompt.count < ClaudeQuizWriter.slideTextLimit + 2_000)

        #expect(!ClaudeQuizWriter.prompt(for: request()).contains("Slide text:"))
        #expect(!ClaudeQuizWriter.prompt(for: request(slideText: "  \n")).contains("Slide text:"))
    }

    @Test("the system prompt carries the stopping and question rules, and the schema is JSON")
    func rules() throws {
        let rules = ClaudeQuizWriter.systemPrompt
        for phrase in ["natural break", "Slide changes", "every 5 minutes", "4 to 8 minutes", "No yes/no", "whiteboard", "keyPoints", "modelAnswer"] {
            #expect(rules.contains(phrase), "missing \(phrase)")
        }
        let schema = try #require(try JSONSerialization.jsonObject(with: Data(ClaudeQuizWriter.schema.utf8)) as? [String: Any])
        #expect(schema["required"] as? [String] == ["checkpoints"])
    }

    @Test("writes a quiz from the reply with the writing model, high effort, and a fingerprint")
    func writesQuiz() async throws {
        let runner = FakeRunner(reply: """
        {"checkpoints":[
          {"time":190,"question":" Why does the invented idea work? ","keyPoints":["a reason","a mechanism"],"modelAnswer":"Because."},
          {"time":170,"question":"Too close","keyPoints":["x","y"],"modelAnswer":"No."}
        ]}
        """)
        let created = Date(timeIntervalSince1970: 1_800_000_000)
        let writer = ClaudeQuizWriter(runner: runner, now: { created })
        let quiz = try await writer.writeQuiz(for: request())

        #expect(quiz.recordingID == 42)
        #expect(quiz.model == "opus")
        #expect(quiz.createdAt == created)
        #expect(quiz.transcriptFingerprint == LectureQuiz.fingerprint(of: request().transcript))
        #expect(quiz.checkpoints.map(\.question) == ["Why does the invented idea work?"])
        #expect(quiz.checkpoints.first?.time == 200.5)

        let call = try #require(runner.calls.first)
        #expect(call.model == .opus)
        #expect(call.effort == .high)
        #expect(call.timeout == 600)
        #expect(call.schema == ClaudeQuizWriter.schema)
        #expect(call.systemPrompt == ClaudeQuizWriter.systemPrompt)
    }

    @Test("a reply of the wrong shape can't be read")
    func wrongShape() async {
        let writer = ClaudeQuizWriter(runner: FakeRunner(reply: #"{"questions":[]}"#), model: .haiku)
        await #expect(throws: ClaudeError.unreadableReply) { try await writer.writeQuiz(for: request()) }
    }
}

@Suite("Claude quiz grader")
struct ClaudeQuizGraderTests {
    private let checkpoint = QuizCheckpoint(
        id: "q01", time: 300, coversFrom: 0,
        question: "Why does the invented idea work?",
        keyPoints: ["it has a reason", "it has a mechanism"],
        modelAnswer: "It works because of a made-up reason."
    )

    private func attempt(_ answer: String, _ verdict: QuizVerdict, _ feedback: String) -> QuizAttempt {
        QuizAttempt(answer: answer, feedback: QuizFeedback(verdict: verdict, feedback: feedback), at: Date(timeIntervalSince1970: 0))
    }

    @Test("the prompt has the question, key points, excerpt, earlier tries, and the try number")
    func prompt() {
        let prompt = ClaudeQuizGrader.prompt(
            answer: "Third answer",
            checkpoint: checkpoint,
            excerpt: "[0:05] Made-up words.",
            earlier: [attempt("First answer", .incorrect, "Hint one."), attempt("Second answer", .partial, "Hint two.")]
        )
        #expect(prompt.contains("Why does the invented idea work?"))
        #expect(prompt.contains("- it has a reason\n- it has a mechanism"))
        #expect(prompt.contains("[0:05] Made-up words."))
        #expect(prompt.contains("Try 1 answer:\nFirst answer"))
        #expect(prompt.contains("Your feedback: Hint two."))
        #expect(prompt.contains("This is try 3. The student's answer:\nThird answer"))
        #expect(!ClaudeQuizGrader.prompt(answer: "A", checkpoint: checkpoint, excerpt: "", earlier: []).contains("earlier tries"))
    }

    @Test("the system prompt forbids giving the answer away and asks for escalating hints")
    func rules() throws {
        let rules = ClaudeQuizGrader.systemPrompt
        for phrase in ["Paraphrase", "NEVER state the missing key point", "Don't repeat a hint", "more specific", "\"you\"", "3 sentences"] {
            #expect(rules.contains(phrase), "missing \(phrase)")
        }
        let schema = try #require(try JSONSerialization.jsonObject(with: Data(ClaudeQuizGrader.schema.utf8)) as? [String: Any])
        #expect(schema["required"] as? [String] == ["verdict", "feedback"])
    }

    @Test("grades with the grading model at low effort and trims the feedback")
    func grades() async throws {
        let runner = FakeRunner(reply: #"{"verdict":"partial","feedback":"  You have the reason. What makes it happen? "}"#)
        let feedback = try await ClaudeQuizGrader(runner: runner).grade("An answer", to: checkpoint, excerpt: "", earlier: [])
        #expect(feedback == QuizFeedback(verdict: .partial, feedback: "You have the reason. What makes it happen?"))
        let call = try #require(runner.calls.first)
        #expect(call.model == .sonnet)
        #expect(call.effort == .low)
        #expect(call.timeout == 90)
    }

    @Test("grades with the model and effort it was made with")
    func chosenEffort() async throws {
        let runner = FakeRunner(reply: #"{"verdict":"sufficient","feedback":"Yes."}"#)
        _ = try await ClaudeQuizGrader(runner: runner, model: .haiku, effort: .max).grade("An answer", to: checkpoint, excerpt: "", earlier: [])
        let call = try #require(runner.calls.first)
        #expect(call.model == .haiku)
        #expect(call.effort == .max)
        #expect(ClaudeCodeRunner.arguments(for: call).contains("max"))
    }

    @Test("an unknown verdict or empty feedback can't be read")
    func unreadable() async {
        let unknown = ClaudeQuizGrader(runner: FakeRunner(reply: #"{"verdict":"great","feedback":"Yes"}"#))
        await #expect(throws: ClaudeError.unreadableReply) { try await unknown.grade("A", to: checkpoint, excerpt: "", earlier: []) }
        let empty = ClaudeQuizGrader(runner: FakeRunner(reply: #"{"verdict":"sufficient","feedback":"  "}"#))
        await #expect(throws: ClaudeError.unreadableReply) { try await empty.grade("A", to: checkpoint, excerpt: "", earlier: []) }
    }
}
