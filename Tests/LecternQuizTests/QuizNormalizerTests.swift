import Foundation
import LecternCore
import Testing
@testable import LecternQuiz

@Suite("Quiz normalizer")
struct QuizNormalizerTests {
    private let transcript = tenMinuteTranscript()
    private let slides = [SlideTime(number: 1, seconds: 0), SlideTime(number: 2, seconds: 200), SlideTime(number: 3, seconds: 430)]

    private func normalize(_ drafts: [CheckpointDraft]) -> [QuizCheckpoint] {
        QuizNormalizer.normalize(drafts, transcript: transcript, slideTimes: slides)
    }

    @Test("sorts by time and assigns ids and coversFrom")
    func sortsAndNumbers() {
        let result = normalize([draft(600, "Third"), draft(190, "First"), draft(345, "Second")])
        #expect(result.map(\.id) == ["q01", "q02", "q03"])
        #expect(result.map(\.question) == ["First", "Second", "Third"])
        #expect(result.map(\.time) == [200, 348, 598])
        #expect(result.map(\.coversFrom) == [0, 200, 348])
    }

    @Test("snaps to a slide change within 15 s, else to the nearest segment end")
    func snapping() {
        #expect(normalize([draft(185)]).first?.time == 200)
        #expect(normalize([draft(215)]).first?.time == 200)
        #expect(normalize([draft(180)]).first?.time == 178)
        #expect(normalize([draft(255)]).first?.time == 258)
    }

    @Test("clamps times into the recording")
    func clamping() {
        #expect(normalize([draft(10_000)]).first?.time == 598)
        // A negative time clamps to 0 and snaps to the first segment end, which is too close to the start to keep.
        #expect(normalize([draft(-30)]).isEmpty)
    }

    @Test("drops empty questions and ones without key points, and trims the rest")
    func dropsEmpty() {
        let noKeyPoints = CheckpointDraft(time: 300, question: "Why?", keyPoints: ["  ", ""], modelAnswer: "A")
        let blank = CheckpointDraft(time: 300, question: "  \n", keyPoints: ["a"], modelAnswer: "A")
        let padded = CheckpointDraft(time: 300, question: "  Why does it work? ", keyPoints: [" a ", ""], modelAnswer: " A. ")
        let result = normalize([noKeyPoints, blank, padded])
        #expect(result.count == 1)
        #expect(result.first?.question == "Why does it work?")
        #expect(result.first?.keyPoints == ["a"])
        #expect(result.first?.modelAnswer == "A.")
    }

    @Test("drops a stop closer than 2 minutes to the previous one or to the start")
    func spacing() {
        // 60 snaps to 58 (too near the start), 290 to 288 (88 s after 200), 430 is 102 s after 328.
        let result = normalize([draft(60), draft(200), draft(290), draft(330), draft(430), draft(460)])
        #expect(result.map(\.time) == [200, 328, 458])
        #expect(result.allSatisfy { $0.time - $0.coversFrom >= 120 })
        #expect(normalize([]).isEmpty)
    }

    @Test("segment ends fall back to the next start when a segment has no end")
    func segmentEnds() {
        let segments = [
            TranscriptSegment(start: 0, text: "a", source: .leccap),
            TranscriptSegment(start: 5, end: 7, text: "b", source: .leccap),
            TranscriptSegment(start: 9, text: "c", source: .leccap),
        ]
        #expect(QuizNormalizer.segmentEnds(segments) == [5, 7, 9])
        #expect(QuizNormalizer.recordingLength(transcript: segments, slideTimes: [SlideTime(number: 2, seconds: 12)]) == 12)
    }

    @Test("the fingerprint is stable and changes with the transcript")
    func fingerprint() {
        let segments = [
            TranscriptSegment(start: 0, text: "a", source: .leccap),
            TranscriptSegment(start: 1.5, end: 3, text: "b", source: .parakeet),
        ]
        // SHA-256 of "0.000\ta\n1.500\tb\n".
        #expect(LectureQuiz.fingerprint(of: segments) == "484b8c3442f631ec358477dfcb6b58f63910a9f24c763af62c7b7005359d7c16")
        #expect(LectureQuiz.fingerprint(of: segments) == LectureQuiz.fingerprint(of: segments))

        var changedText = segments
        changedText[1].text = "c"
        #expect(LectureQuiz.fingerprint(of: changedText) != LectureQuiz.fingerprint(of: segments))
        var changedTime = segments
        changedTime[1].start = 1.6
        #expect(LectureQuiz.fingerprint(of: changedTime) != LectureQuiz.fingerprint(of: segments))
        var changedEnd = segments
        changedEnd[1].end = 4
        #expect(LectureQuiz.fingerprint(of: changedEnd) == LectureQuiz.fingerprint(of: segments))
    }
}
