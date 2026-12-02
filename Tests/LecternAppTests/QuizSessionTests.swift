import Foundation
import LecternCore
import Testing
@testable import LecternPlayer

/// Invented checkpoints at 5 and 10 minutes.
private let checkpoints = [
    QuizCheckpoint(id: "q01", time: 300, coversFrom: 0, question: "What is a fake?", keyPoints: ["it's fake"], modelAnswer: "A fake."),
    QuizCheckpoint(id: "q02", time: 600, coversFrom: 300, question: "Why fakes?", keyPoints: ["tests"], modelAnswer: "For tests."),
]

private let fakeQuiz = LectureQuiz(
    recordingID: 7,
    transcriptFingerprint: "fake",
    model: "fake",
    createdAt: Date(timeIntervalSince1970: 0),
    checkpoints: checkpoints
)

/// The verdicts it returns, in order, or an error when the script says so. It remembers what it was asked.
private actor ScriptedGrader: QuizGrading {
    enum Step { case verdict(QuizVerdict), failure }
    struct Failure: LocalizedError {
        var errorDescription: String? { "Claude Code didn't answer." }
    }

    private var script: [Step]
    private(set) var calls: [(answer: String, excerpt: String, earlier: Int)] = []

    init(_ script: [Step]) { self.script = script }

    func grade(_ answer: String, to checkpoint: QuizCheckpoint, excerpt: String, earlier: [QuizAttempt]) async throws -> QuizFeedback {
        calls.append((answer, excerpt, earlier.count))
        let step = script.isEmpty ? Step.verdict(.incorrect) : script.removeFirst()
        switch step {
        case .verdict(let verdict): return QuizFeedback(verdict: verdict, feedback: "fake \(verdict.rawValue)")
        case .failure: throw Failure()
        }
    }
}

/// Waits for grading in flight to finish.
@MainActor
private func settle(_ session: QuizSession) async {
    for _ in 0..<200 where session.isGrading {
        try? await Task.sleep(for: .milliseconds(5))
    }
}

@MainActor
private final class Outcomes {
    var all: [QuizOutcome] = []
}

@MainActor
private func makeSession(_ grader: any QuizGrading, outcomes: Outcomes, finished: Set<String> = []) -> QuizSession {
    QuizSession(quiz: fakeQuiz, grader: grader, finished: finished, isOn: true) { outcomes.all.append($0) }
}

// MARK: Crossing

@Test func normalPlayCrossesACheckpoint() {
    let hit = crossedCheckpoint(in: checkpoints, from: 299.9, to: 300.15, finished: [], isOn: true)
    #expect(hit?.id == "q01")
    // Landing exactly on it counts; leaving from it doesn't.
    #expect(crossedCheckpoint(in: checkpoints, from: 299.75, to: 300, finished: [], isOn: true)?.id == "q01")
    #expect(crossedCheckpoint(in: checkpoints, from: 300, to: 300.25, finished: [], isOn: true) == nil)
    #expect(crossedCheckpoint(in: checkpoints, from: 290, to: 290.25, finished: [], isOn: true) == nil)
}

@Test func threeTimesSpeedStillCrosses() {
    // A 0.25 s tick at 3× moves 0.75 s.
    #expect(crossedCheckpoint(in: checkpoints, from: 299.5, to: 300.25, finished: [], isOn: true)?.id == "q01")
}

@Test func aSeekOverACheckpointDoesNotCross() {
    #expect(crossedCheckpoint(in: checkpoints, from: 290, to: 310, finished: [], isOn: true) == nil)
    #expect(crossedCheckpoint(in: checkpoints, from: 295, to: 305, finished: [], isOn: true) == nil)
    // Right after a seek there's no previous tick.
    #expect(crossedCheckpoint(in: checkpoints, from: nil, to: 300.1, finished: [], isOn: true) == nil)
}

@Test func jumpingBackDoesNotCross() {
    #expect(crossedCheckpoint(in: checkpoints, from: 300.5, to: 299.5, finished: [], isOn: true) == nil)
    #expect(crossedCheckpoint(in: checkpoints, from: 700, to: 100, finished: [], isOn: true) == nil)
}

@Test func finishedCheckpointsNeverCross() {
    #expect(crossedCheckpoint(in: checkpoints, from: 299.9, to: 300.15, finished: ["q01"], isOn: true) == nil)
    #expect(crossedCheckpoint(in: checkpoints, from: 599.9, to: 600.15, finished: ["q01"], isOn: true)?.id == "q02")
}

@Test func nothingCrossesWithQuestionsOff() {
    #expect(crossedCheckpoint(in: checkpoints, from: 299.9, to: 300.15, finished: [], isOn: false) == nil)
}

// MARK: Session

@MainActor
@Test func aBlankAnswerIsIgnored() async {
    let grader = ScriptedGrader([.verdict(.sufficient)])
    let outcomes = Outcomes()
    let session = makeSession(grader, outcomes: outcomes)
    session.open(checkpoints[0])
    session.draft = "   \n "
    #expect(!session.canSubmit)
    session.submit()
    #expect(!session.isGrading)
    await settle(session)
    #expect(session.attempts.isEmpty)
    #expect(await grader.calls.isEmpty)
}

@MainActor
@Test func partialThenSufficientAllowsContinue() async {
    let grader = ScriptedGrader([.verdict(.partial), .verdict(.sufficient)])
    let outcomes = Outcomes()
    let session = makeSession(grader, outcomes: outcomes)
    session.transcript = [
        TranscriptSegment(start: 10, text: "fake words", source: .leccap),
        TranscriptSegment(start: 304, text: "just after", source: .leccap),
        TranscriptSegment(start: 400, text: "too late", source: .leccap),
    ]
    session.open(checkpoints[0])

    session.draft = "a fake"
    session.submit()
    #expect(session.isGrading)
    await settle(session)
    #expect(session.feedback?.verdict == .partial)
    #expect(!session.canContinue)

    session.draft = "a fake is a stand-in"
    session.submit()
    await settle(session)
    #expect(session.feedback?.verdict == .sufficient)
    #expect(session.canContinue)
    #expect(!session.canSubmit)

    let calls = await grader.calls
    #expect(calls.map(\.answer) == ["a fake", "a fake is a stand-in"])
    #expect(calls.map(\.earlier) == [0, 1])
    // The excerpt runs from where the part starts to 5 s past the checkpoint.
    #expect(calls[0].excerpt == "[0:10] fake words\n[5:04] just after")

    session.proceed()
    #expect(session.active == nil)
    #expect(outcomes.all.count == 1)
    #expect(outcomes.all.first?.result == .passed)
    #expect(outcomes.all.first?.attempts.count == 2)
    #expect(session.finished.contains("q01"))
}

@MainActor
@Test func showAnswerUnlocksAfterTwoTries() async {
    let grader = ScriptedGrader([.verdict(.incorrect), .verdict(.partial)])
    let outcomes = Outcomes()
    let session = makeSession(grader, outcomes: outcomes)
    session.open(checkpoints[0])

    session.draft = "one"
    session.submit()
    await settle(session)
    #expect(!session.canReveal)
    session.reveal()
    #expect(!session.isRevealed)

    session.draft = "two"
    session.submit()
    await settle(session)
    #expect(session.canReveal)
    session.reveal()
    #expect(session.isRevealed)
    #expect(session.canContinue)
    #expect(!session.canSubmit)

    session.proceed()
    #expect(outcomes.all.map(\.result) == [.revealed])
}

@MainActor
@Test func skipRecordsSkippedOnce() async {
    let outcomes = Outcomes()
    let session = makeSession(ScriptedGrader([]), outcomes: outcomes)
    var ended = 0
    session.onEnd = { ended += 1 }
    session.open(checkpoints[1])
    session.skip()
    session.skip()
    session.proceed()
    #expect(outcomes.all.count == 1)
    #expect(outcomes.all.first?.result == .skipped)
    #expect(outcomes.all.first?.checkpointID == "q02")
    #expect(outcomes.all.first?.recordingID == 7)
    #expect(outcomes.all.first?.attempts.isEmpty == true)
    #expect(ended == 1)
    #expect(session.finished == ["q02"])
}

@MainActor
@Test func aGraderErrorCanBeRetried() async {
    let grader = ScriptedGrader([.failure, .verdict(.sufficient)])
    let outcomes = Outcomes()
    let session = makeSession(grader, outcomes: outcomes)
    session.open(checkpoints[0])
    session.draft = "my answer"
    session.submit()
    await settle(session)
    #expect(session.gradingError == "Claude Code didn't answer.")
    #expect(session.attempts.isEmpty)

    session.retry()
    await settle(session)
    #expect(session.gradingError == nil)
    #expect(session.feedback?.verdict == .sufficient)
    #expect(await grader.calls.map(\.answer) == ["my answer", "my answer"])
    session.proceed()
    #expect(outcomes.all.count == 1)
    #expect(outcomes.all.first?.attempts.map(\.answer) == ["my answer"])
}

@MainActor
@Test func turningQuestionsOffClosesTheOpenOneAsSkipped() {
    let outcomes = Outcomes()
    let session = makeSession(ScriptedGrader([]), outcomes: outcomes)
    session.open(checkpoints[0])
    session.isOn = false
    #expect(session.active == nil)
    #expect(outcomes.all.map(\.result) == [.skipped])
}

#if DEBUG
@Test func theDevelopmentGraderPassesEightWords() async throws {
    let grader = DevelopmentQuizGrader()
    let long = try await grader.grade("one two three four five six seven eight", to: checkpoints[0], excerpt: "", earlier: [])
    let short = try await grader.grade("one two three", to: checkpoints[0], excerpt: "", earlier: [])
    #expect(long.verdict == .sufficient)
    #expect(short.verdict == .partial)
}
#endif
