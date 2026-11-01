import LecternCore
import Testing
@testable import LecternTranscripts

/// One segment per text, starting every 7 seconds from zero.
private func segments(_ texts: [String]) -> [TranscriptSegment] {
    texts.enumerated().map { index, text in
        TranscriptSegment(start: Double(index * 7), text: text, source: .leccap)
    }
}

/// The filtered text of each segment, and the change lines.
private func filter(_ texts: [String]) -> (texts: [String], changes: [String]) {
    let result = RepeatFilter.apply(to: segments(texts))
    return (result.segments.map(\.text), result.changes)
}

@Test func threeWordPhraseThreeTimesIsCutToOne() {
    let result = filter(["one two three one two three one two three done"])
    #expect(result.texts == ["one two three done"])
    #expect(result.changes == ["[00:00] repeat x3 cut to one: one two three"])
}

@Test func threeWordPhraseTwiceIsKept() {
    let result = filter(["one two three one two three done"])
    #expect(result.texts == ["one two three one two three done"])
    #expect(result.changes.isEmpty)
}

@Test func twoWordPhraseFourTimesIsKept() {
    let result = filter(["the end the end the end the end now"])
    #expect(result.texts == ["the end the end the end the end now"])
    #expect(result.changes.isEmpty)
}

@Test func twoWordPhraseFiveTimesIsCutToOne() {
    let result = filter(["the end the end the end the end the end now"])
    #expect(result.texts == ["the end now"])
    #expect(result.changes == ["[00:00] repeat x5 cut to one: the end"])
}

@Test func oneWordFourTimesIsKept() {
    let result = filter(["No, no, no, no, that's the wrong picture."])
    #expect(result.texts == ["No, no, no, no, that's the wrong picture."])
    #expect(result.changes.isEmpty)
}

@Test func oneWordFiveTimesIsCutToOne() {
    let result = filter(["Okay. Okay. Okay. Okay. Okay. Next."])
    #expect(result.texts == ["Okay. Next."])
    #expect(result.changes == ["[00:00] repeat x5 cut to one: Okay."])
}

@Test func caseAndPunctuationDoNotChangeTheMatch() {
    let result = filter(["Okay. okay OKAY, okay! okay"])
    #expect(result.texts == ["Okay."])
    #expect(result.changes == ["[00:00] repeat x5 cut to one: Okay."])
}

@Test func loopSpanningSegmentsIsCutAcrossThem() {
    let result = RepeatFilter.apply(to: segments(["one two three one two", "three one two three"]))
    #expect(result.segments.map(\.text) == ["one two three"])
    #expect(result.segments[0].changes == ["[00:00] repeat x3 cut to one: one two three"])
    #expect(result.changes == result.segments[0].changes)
}

@Test func twelveWordPhraseIsCheckedAndThirteenIsNot() {
    let twelve = "alpha bravo charlie delta echo foxtrot golf hotel india juliet kilo lima"
    let cut = filter(["\(twelve) \(twelve) \(twelve) done"])
    #expect(cut.texts == ["\(twelve) done"])
    #expect(cut.changes == ["[00:00] repeat x3 cut to one: \(twelve)"])

    let thirteen = "\(twelve) mike"
    let kept = filter(["\(thirteen) \(thirteen) \(thirteen)"])
    #expect(kept.texts == ["\(thirteen) \(thirteen) \(thirteen)"])
    #expect(kept.changes.isEmpty)
}

@Test func dashesAreNeverPartOfALoop() {
    let result = filter(["- - - - - - -"])
    #expect(result.texts == ["- - - - - - -"])
    #expect(result.changes.isEmpty)
}

@Test func stutterAndNormalRepetitionSurvive() {
    let texts = [
        "I- I think the picture",
        "We try, we try again",
        "That's the idea, that's the idea",
        "No, no, no, no",
    ]
    let result = filter(texts)
    #expect(result.texts == texts)
    #expect(result.changes.isEmpty)
}

@Test func emptySegmentsAreDropped() {
    let result = filter(["", "keep this", "   "])
    #expect(result.texts == ["keep this"])
}

@Test func whitespaceRunsCollapseToOneSpace() {
    let result = filter(["one   two\tthree"])
    #expect(result.texts == ["one two three"])
    #expect(result.changes.isEmpty)
}

@Test func keepsTimingAndSourceOfTheSegment() {
    let input = [
        TranscriptSegment(start: 12, end: 15, text: "x y z x y z x y z", source: .parakeet),
    ]
    let result = RepeatFilter.apply(to: input).segments
    #expect(result == [
        TranscriptSegment(
            start: 12, end: 15, text: "x y z", source: .parakeet,
            changes: ["[00:12] repeat x3 cut to one: x y z"]
        ),
    ])
}

@Test func hourTimestampsUseHourMinuteSecond() {
    let input = [TranscriptSegment(start: 3725.9, text: "a b c a b c a b c", source: .leccap)]
    let result = RepeatFilter.apply(to: input)
    #expect(result.changes == ["[1:02:05] repeat x3 cut to one: a b c"])
}

@Test func severalLoopsAreListedInOrder() {
    let result = filter(["a b c a b c a b c d e f d e f d e f"])
    #expect(result.texts == ["a b c d e f"])
    #expect(result.changes == [
        "[00:00] repeat x3 cut to one: a b c",
        "[00:00] repeat x3 cut to one: d e f",
    ])
}
