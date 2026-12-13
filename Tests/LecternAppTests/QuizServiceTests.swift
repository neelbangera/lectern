import Foundation
import LecternCore
@testable import LecternPlayer
import LecternQuiz
import Testing
@testable import LecternApp

// MARK: - The service

@Test func aCachedQuizForTheSameTranscriptIsNotWrittenAgain() async throws {
    let defaults = ThrowawayDefaults()
    defer { defaults.remove() }
    let cached = fakeQuiz(model: "cached")
    let store = FakeQuizStore(quizzes: [cached])
    let log = FakeQuizWriterLog()
    let service = fakeQuizService(store: store, log: log, defaults: defaults.defaults)

    let quiz = try await service.quiz(for: fakeQuizRequest())

    #expect(quiz == cached)
    #expect(log.writes == 0)
    #expect(await store.saves == 0)
    #expect(await service.cachedQuiz(recordingID: 7, transcript: fakeQuizTranscript()) == cached)
}

@Test func aChangedTranscriptGetsNewQuestionsFromTheQuestionModel() async throws {
    let defaults = ThrowawayDefaults()
    defer { defaults.remove() }
    defaults.defaults.set(ClaudeModel.sonnet.rawValue, forKey: QuizSettings.writingModelKey)
    defaults.defaults.set(ClaudeEffort.max.rawValue, forKey: QuizSettings.writingEffortKey)
    let store = FakeQuizStore(quizzes: [fakeQuiz(fingerprint: "from the temporary transcript")])
    let log = FakeQuizWriterLog()
    let service = fakeQuizService(store: store, log: log, defaults: defaults.defaults)

    #expect(await service.cachedQuiz(recordingID: 7, transcript: fakeQuizTranscript()) == nil)
    let quiz = try #require(try await service.quiz(for: fakeQuizRequest()))

    #expect(quiz.transcriptFingerprint == LectureQuiz.fingerprint(of: fakeQuizTranscript()))
    #expect(log.choices == [ClaudeChoice(model: .sonnet, effort: .max)])
    #expect(await store.saves == 1)
    #expect(await store.quiz(for: 7) == quiz)
}

@Test func theQuestionModelDefaultsToOpus() async throws {
    let defaults = ThrowawayDefaults()
    defer { defaults.remove() }
    let log = FakeQuizWriterLog()
    let service = fakeQuizService(log: log, defaults: defaults.defaults)

    _ = try await service.quiz(for: fakeQuizRequest())

    #expect(log.models == [.opus])
}

@Test func twoRequestsAtOnceWriteOnce() async throws {
    let defaults = ThrowawayDefaults()
    defer { defaults.remove() }
    let store = FakeQuizStore()
    let log = FakeQuizWriterLog()
    let service = fakeQuizService(store: store, log: log, defaults: defaults.defaults, delay: .milliseconds(200))

    async let first = service.quiz(for: fakeQuizRequest())
    async let second = service.quiz(for: fakeQuizRequest())
    let (a, b) = try await (first, second)

    #expect(a != nil)
    #expect(a == b)
    #expect(log.writes == 1)
    #expect(await store.saves == 1)

    // Once saved, a later request reads the store.
    _ = try await service.quiz(for: fakeQuizRequest())
    #expect(log.writes == 1)
}

@Test func aShortOrMissingTranscriptIsNotQuizzed() async throws {
    let defaults = ThrowawayDefaults()
    defer { defaults.remove() }
    let log = FakeQuizWriterLog()
    let service = fakeQuizService(log: log, defaults: defaults.defaults)

    #expect(try await service.quiz(for: fakeQuizRequest(transcript: fakeQuizTranscript(length: 200))) == nil)
    #expect(try await service.quiz(for: fakeQuizRequest(transcript: [])) == nil)
    #expect(log.writes == 0)
    #expect(!QuizService.isLongEnough(fakeQuizTranscript(length: 200)))
    #expect(QuizService.isLongEnough(fakeQuizTranscript(length: 240)))
}

@Test func cancellingTheOnlyRequestStopsTheWrite() async throws {
    let defaults = ThrowawayDefaults()
    defer { defaults.remove() }
    let store = FakeQuizStore()
    let log = FakeQuizWriterLog()
    let service = fakeQuizService(store: store, log: log, defaults: defaults.defaults, delay: .seconds(30))

    let request = Task { try await service.quiz(for: fakeQuizRequest()) }
    for _ in 0..<200 where log.writes == 0 {
        try await Task.sleep(for: .milliseconds(10))
    }
    request.cancel()
    for _ in 0..<200 where log.cancelled == 0 {
        try await Task.sleep(for: .milliseconds(10))
    }

    #expect(log.cancelled == 1)
    #expect(await store.saves == 0)
}

// MARK: - The grader follows Settings

/// Records which model and effort graded each answer.
private final class GradingLog: @unchecked Sendable {
    private let lock = NSLock()
    private var _choices: [ClaudeChoice] = []
    var choices: [ClaudeChoice] { lock.withLock { _choices } }
    func add(_ choice: ClaudeChoice) { lock.withLock { _choices.append(choice) } }
}

private struct ModelNamingGrader: QuizGrading {
    let choice: ClaudeChoice
    let log: GradingLog

    func grade(_ answer: String, to checkpoint: QuizCheckpoint, excerpt: String, earlier: [QuizAttempt]) async throws -> QuizFeedback {
        log.add(choice)
        return QuizFeedback(verdict: .partial, feedback: choice.model.rawValue)
    }
}

@Test func theGraderUsesTheModelAndEffortChosenWhenTheAnswerIsSent() async throws {
    let defaults = ThrowawayDefaults()
    defer { defaults.remove() }
    let log = GradingLog()
    let settings = defaults.defaults
    let grader = SettingsQuizGrader(
        choice: QuizSettings.gradingReader(settings),
        makeGrader: { ModelNamingGrader(choice: $0, log: log) }
    )
    let checkpoint = fakeQuiz().checkpoints[0]

    _ = try await grader.grade("first", to: checkpoint, excerpt: "", earlier: [])
    settings.set(ClaudeModel.haiku.rawValue, forKey: QuizSettings.gradingModelKey)
    _ = try await grader.grade("second", to: checkpoint, excerpt: "", earlier: [])
    settings.set(ClaudeModel.fable.rawValue, forKey: QuizSettings.gradingModelKey)
    settings.set(ClaudeEffort.xhigh.rawValue, forKey: QuizSettings.gradingEffortKey)
    _ = try await grader.grade("third", to: checkpoint, excerpt: "", earlier: [])

    #expect(log.choices == [
        ClaudeChoice(model: .sonnet, effort: .low),
        ClaudeChoice(model: .haiku, effort: .low),
        ClaudeChoice(model: .fable, effort: .xhigh),
    ])
}

@Test func quizSettingsDefaults() {
    let defaults = ThrowawayDefaults()
    defer { defaults.remove() }
    #expect(QuizSettings.isEnabled(defaults.defaults))
    #expect(QuizSettings.grading(defaults.defaults) == ClaudeChoice(model: .sonnet, effort: .low))
    #expect(QuizSettings.writing(defaults.defaults) == ClaudeChoice(model: .opus, effort: .high))
    defaults.defaults.set("not a model", forKey: QuizSettings.gradingModelKey)
    defaults.defaults.set("not an effort", forKey: QuizSettings.gradingEffortKey)
    #expect(QuizSettings.grading(defaults.defaults) == .defaultGrading)
}

// MARK: - Attaching to the player

/// A player for a fake recording. The URL is never loaded, so it makes no request.
@MainActor
private func quizContent(transcript: [TranscriptSegment] = fakeQuizTranscript(), defaults: UserDefaults) -> (PlayerModel, PlayerContent) {
    let info = PlaybackInfo(
        mp4URL: URL(fileURLWithPath: "/nonexistent.mp4"),
        frameSize: Size(width: 1920, height: 800),
        videoRect: nil,
        slidesRect: nil
    )
    let player = PlayerModel(title: "Fake", info: info, transcript: transcript)
    let content = PlayerContent(
        courseID: 1, name: "FAKE 101 · Lecture 01", title: "FAKE 101 · Lecture 01 · final transcript",
        info: info, transcript: transcript, transcriptState: .final,
        memory: PlayerMemory(defaults: defaults, courseID: 1, recordingID: 7)
    )
    return (player, content)
}

@MainActor
@Test func withQuestionsOffNothingIsAttached() async {
    let quizzes = FakeQuizzes(quiz: fakeQuiz())
    let (app, defaults) = makeTestModel(quizzes: quizzes)
    defer { defaults.remove() }
    defaults.defaults.set(false, forKey: QuizSettings.enabledKey)
    let (player, content) = quizContent(defaults: defaults.defaults)
    defer { player.stop() }

    await app.attachQuiz(to: player, recordingID: 7, content: content)

    #expect(player.quiz == nil)
    #expect(player.quizStatus == nil)
    #expect(await quizzes.calls == 0)
}

@MainActor
@Test func aSavedQuizAttachesWithItsFinishedQuestions() async throws {
    let defaults = ThrowawayDefaults()
    defer { defaults.remove() }
    let store = FakeQuizStore(quizzes: [fakeQuiz()], finished: ["q01"])
    let log = FakeQuizWriterLog()
    let (app, appDefaults) = makeTestModel(quizzes: fakeQuizService(store: store, log: log, defaults: defaults.defaults))
    defer { appDefaults.remove() }
    let (player, content) = quizContent(defaults: appDefaults.defaults)
    defer { player.stop() }

    await app.attachQuiz(to: player, recordingID: 7, content: content)

    let session = try #require(player.quiz)
    #expect(session.quiz == fakeQuiz())
    #expect(session.finished == ["q01"])
    #expect(session.isOn)
    #expect(player.quizStatus == nil)
    #expect(log.writes == 0)
}

@MainActor
@Test func aWriterErrorShowsItsTextInTheStatus() async {
    let defaults = ThrowawayDefaults()
    defer { defaults.remove() }
    let (app, appDefaults) = makeTestModel(quizzes: fakeQuizService(defaults: defaults.defaults, error: .notSignedIn))
    defer { appDefaults.remove() }
    let (player, content) = quizContent(defaults: appDefaults.defaults)
    defer { player.stop() }

    await app.attachQuiz(to: player, recordingID: 7, content: content)

    #expect(player.quiz == nil)
    #expect(player.quizStatus == "Questions unavailable: " + (ClaudeError.notSignedIn.errorDescription ?? ""))
}

@MainActor
@Test func aShortRecordingSaysWhyItHasNoQuestions() async {
    let defaults = ThrowawayDefaults()
    defer { defaults.remove() }
    let log = FakeQuizWriterLog()
    let (app, appDefaults) = makeTestModel(quizzes: fakeQuizService(log: log, defaults: defaults.defaults))
    defer { appDefaults.remove() }
    let (player, content) = quizContent(transcript: fakeQuizTranscript(length: 120), defaults: appDefaults.defaults)
    defer { player.stop() }

    await app.attachQuiz(to: player, recordingID: 7, content: content)

    #expect(player.quiz == nil)
    #expect(player.quizStatus == "No questions: this recording is too short.")
    #expect(log.writes == 0)
}

@MainActor
@Test func aWrittenQuizRecordsOutcomesInTheStore() async throws {
    let defaults = ThrowawayDefaults()
    defer { defaults.remove() }
    let store = FakeQuizStore()
    let (app, appDefaults) = makeTestModel(quizzes: fakeQuizService(store: store, defaults: defaults.defaults))
    defer { appDefaults.remove() }
    let (player, content) = quizContent(defaults: appDefaults.defaults)
    defer { player.stop() }

    await app.attachQuiz(to: player, recordingID: 7, content: content)
    let session = try #require(player.quiz)
    #expect(player.quizStatus == nil)
    #expect(session.quiz.model == "opus")

    player.playbackTicked(299.8)
    player.playbackTicked(300.05)
    #expect(session.active?.id == "q01")
    session.skip()
    for _ in 0..<100 where await store.outcomes.isEmpty {
        try await Task.sleep(for: .milliseconds(10))
    }
    #expect(await store.outcomes.map(\.result) == [.skipped])
}

@Test func claudeCodeCheckReportsAMissingInstall() async {
    struct NeverRuns: ClaudeRunning {
        func run(_ call: ClaudeCall) async throws -> Data { throw ClaudeError.timedOut }
    }
    let missing = await ClaudeCodeCheck.run(runner: NeverRuns(), isInstalled: { false })
    #expect(!missing.ok)
    #expect(missing.message == ClaudeError.notInstalled.errorDescription)

    let failing = await ClaudeCodeCheck.run(runner: NeverRuns(), isInstalled: { true })
    #expect(failing.message == ClaudeError.timedOut.errorDescription)
}
