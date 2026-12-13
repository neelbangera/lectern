import Foundation
import LecternCore
import Testing
@testable import LecternPlayer

/// Grades everything sufficient.
private struct PassingGrader: QuizGrading {
    func grade(_ answer: String, to checkpoint: QuizCheckpoint, excerpt: String, earlier: [QuizAttempt]) async throws -> QuizFeedback {
        QuizFeedback(verdict: .sufficient, feedback: "fine")
    }
}

/// A model with no video panels and no memory. The URL is never loaded, so it makes no request.
@MainActor
private func quizPlayer() -> PlayerModel {
    PlayerModel(
        title: "Fake",
        info: PlaybackInfo(
            mp4URL: URL(fileURLWithPath: "/nonexistent.mp4"),
            frameSize: Size(width: 1920, height: 800),
            videoRect: nil,
            slidesRect: nil
        ),
        transcript: []
    )
}

@MainActor
private func quizSession(finished: Set<String> = [], isOn: Bool = true) -> QuizSession {
    let quiz = LectureQuiz(
        recordingID: 1,
        transcriptFingerprint: "fake",
        model: "fake",
        createdAt: Date(timeIntervalSince1970: 0),
        checkpoints: [
            QuizCheckpoint(id: "q01", time: 100, coversFrom: 40, question: "Fake?", keyPoints: [], modelAnswer: "Fake."),
        ]
    )
    return QuizSession(quiz: quiz, grader: PassingGrader(), finished: finished, isOn: isOn) { _ in }
}

@MainActor
@Test func crossingACheckpointPausesAndOpensIt() {
    let model = quizPlayer()
    defer { model.stop() }
    let session = quizSession()
    model.attachQuiz(session)
    #expect(model.quiz === session)
    model.player.play()

    model.playbackTicked(99.8)
    #expect(!model.isQuestionOpen)
    model.playbackTicked(100.05)
    #expect(session.active?.id == "q01")
    #expect(model.isQuestionOpen)
    #expect(model.player.rate == 0)

    // Play can't resume while it's open.
    model.togglePlaying()
    #expect(model.player.rate == 0)
}

@MainActor
@Test func aSeekOverAnUnansweredQuestionGoesThrough() {
    let model = quizPlayer()
    defer { model.stop() }
    let session = quizSession()
    model.attachQuiz(session)

    model.playbackTicked(60)
    for target in [150.0, 20, 100] {
        model.seek(to: target)
        #expect(model.currentTime == target)
        #expect(session.active == nil)
    }
}

@MainActor
@Test(arguments: [150.0, 50])
func aSeekWhileAQuestionIsOpenClosesItAndPlays(target: Double) {
    let model = quizPlayer()
    defer { model.stop() }
    let session = quizSession()
    model.attachQuiz(session)
    model.playbackTicked(99.8)
    model.playbackTicked(100.05)
    #expect(model.isQuestionOpen)

    model.seek(to: target)
    #expect(model.currentTime == target)
    #expect(!model.isQuestionOpen)
    // Not ended, so playing up to it opens it again.
    #expect(!session.finished.contains("q01"))
    #expect(model.player.rate == 1)
}

@MainActor
@Test func aFinishedOrOffQuizDoesNotPause() {
    for session in [quizSession(finished: ["q01"]), quizSession(isOn: false)] {
        let model = quizPlayer()
        model.attachQuiz(session)
        model.playbackTicked(99.8)
        model.playbackTicked(100.05)
        #expect(session.active == nil)
        model.stop()
    }
}

@MainActor
@Test func replayingClosesTheQuestionAndItOpensAgainWhenReached() {
    let model = quizPlayer()
    defer { model.stop() }
    let session = quizSession()
    model.attachQuiz(session)
    model.playbackTicked(99.8)
    model.playbackTicked(100.05)
    #expect(model.isQuestionOpen)

    model.replayQuizPart()
    #expect(session.active == nil)
    #expect(model.currentTime == 40)
    #expect(!session.finished.contains("q01"))

    // Once the seek has landed, playing on reaches the checkpoint again.
    model.playbackTicked(40)
    model.playbackTicked(99.9)
    #expect(session.active == nil)
    model.playbackTicked(99.95)
    model.playbackTicked(100.1)
    #expect(session.active?.id == "q01")
}

@MainActor
@Test func theQKeyTurnsQuestionsOffAndSkipsTheOpenOne() {
    let model = quizPlayer()
    defer { model.stop() }
    let session = quizSession()
    model.attachQuiz(session)
    model.playbackTicked(99.8)
    model.playbackTicked(100.05)
    model.toggleQuiz()
    #expect(!session.isOn)
    #expect(session.active == nil)
    #expect(session.finished.contains("q01"))
}
