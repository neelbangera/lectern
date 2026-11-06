import LecternCore
import Testing
@testable import LecternPlayer

// Skip to start: where the class proper begins, and when the button is offered. Fixtures are invented lines.

private func line(_ start: Double, _ text: String) -> TranscriptSegment {
    TranscriptSegment(start: start, text: text, source: .parakeet)
}

/// "Okay." every 5 seconds for 5 minutes, then the class starts at 300 s.
private let okayThenClass: [TranscriptSegment] = {
    let okays = stride(from: 0.0, to: 300, by: 5).map { line($0, "Okay.") }
    return okays + [
        line(300, "Today we cover the proof."),
        line(305, "Start with the base case."),
        line(312, "Then the induction step."),
    ]
}()

@Test func classStartIsNilForAnEmptyTranscript() {
    #expect(classStart(in: []) == nil)
}

@Test func classStartIsNilWhenSpeechStartsAtOnce() {
    let segments = [line(0, "Welcome back."), line(4, "Today is about sets."), line(9, "Any questions so far?")]
    #expect(classStart(in: segments) == nil)
}

@Test func classStartIsNilWhenTheSteadyRunStartsExactlyAtOneMinute() {
    let segments = [line(60, "Welcome back."), line(65, "Today is about sets."), line(70, "Any questions?")]
    #expect(classStart(in: segments) == nil)
}

@Test func classStartIsTheFirstSteadyLineAfterFiveMinutesOfOkay() {
    #expect(classStart(in: okayThenClass) == 300)
}

@Test func classStartTreatsDifferentSpellingsOfARepeatAsDuplicates() {
    let fillers = ["Okay.", "okay", "OKAY!", "Okay..."].enumerated().map { line(Double($0.offset) * 30, $0.element) }
    let segments = fillers + [line(120, "Today we cover sets."), line(125, "Start with subsets."), line(130, "Then unions.")]
    #expect(classStart(in: segments) == 120)
}

@Test func classStartIsNilWhenNoThreeLinesFallWithinAMinute() {
    let segments = [line(0, "First point."), line(200, "Second point."), line(400, "Third point.")]
    #expect(classStart(in: segments) == nil)
}

@Test func skipToStartIsOfferedForAnUnstartedRecordingBeforeTheClass() {
    #expect(skipToStartTarget(in: okayThenClass, at: 0, savedPosition: nil) == 300)
    #expect(skipToStartTarget(in: okayThenClass, at: 120, savedPosition: 29) == 300)
}

@Test func skipToStartIsHiddenOnceTheRecordingHasStarted() {
    #expect(skipToStartTarget(in: okayThenClass, at: 0, savedPosition: 30) == nil)
    #expect(skipToStartTarget(in: okayThenClass, at: 0, savedPosition: 600) == nil)
}

@Test func skipToStartIsHiddenOnceThePlayheadIsAtTheClass() {
    #expect(skipToStartTarget(in: okayThenClass, at: 300, savedPosition: nil) == nil)
    #expect(skipToStartTarget(in: okayThenClass, at: 340, savedPosition: nil) == nil)
}

@Test func skipToStartIsHiddenWithoutAClassStart() {
    let startsAtOnce = [line(0, "Welcome back."), line(4, "Today is about sets."), line(9, "Any questions?")]
    #expect(skipToStartTarget(in: startsAtOnce, at: 0, savedPosition: nil) == nil)
    #expect(skipToStartTarget(in: [], at: 0, savedPosition: nil) == nil)
}
