import Foundation
import LecternCore
import Testing
@testable import LecternQuiz

/// Runs the real Claude Code CLI. Only with `LECTERN_LIVE_CLAUDE=1`; it uses the owner's Claude login and takes a minute or two.
@Suite("Live Claude Code", .enabled(if: ProcessInfo.processInfo.environment["LECTERN_LIVE_CLAUDE"] == "1"))
struct LiveClaudeTests {
    /// A made-up six-minute lecture on truss and suspension bridges, with a slide change at 170 s.
    private static let lines = [
        "Okay, let's get started, can everyone hear me in the back?",
        "Alright, a quick reminder that the made-up homework is due Friday.",
        "Today we look at why bridges are built out of triangles.",
        "A truss is a frame of straight members joined at their ends into triangles.",
        "The key property is that a triangle can't change shape unless one of its sides changes length.",
        "A square, by contrast, can fold into a rhombus while every side keeps its length.",
        "So when a load pushes on a triangle, the shape holds and the force travels along the members.",
        "Because the joints are pins, each member only carries force along its own length.",
        "That means every member is either being stretched, which is tension, or squeezed, which is compression.",
        "No member is being bent, and bending is what makes beams sag and need to be thick.",
        "So a truss uses much less material than a solid beam for the same span.",
        "Top chord members in a simple truss bridge are usually in compression.",
        "Bottom chord members are usually in tension, pulled apart by the load.",
        "Engineers make compression members thicker so they don't buckle.",
        "Tension members can be slender, since pulling doesn't cause buckling.",
        "Okay, so that's the truss idea: triangles keep shape, members carry pure tension or compression.",
        "Any questions on trusses before we move on?",
        "Next slide. Now let's talk about suspension bridges.",
        "In a suspension bridge the deck hangs from vertical cables called hangers.",
        "The hangers attach to two big main cables draped over tall towers.",
        "The main cables are entirely in tension; steel is very strong when pulled.",
        "The towers push the load down into the ground, so the towers are in compression.",
        "At each end the main cables are tied into massive anchorages that resist the pull.",
        "Without the anchorages the cables would just pull the towers inward and collapse.",
        "This design lets suspension bridges span much farther than trusses.",
        "The weakness is that a light, flexible deck can move a lot in wind.",
        "So designers add stiffening girders or shape the deck aerodynamically.",
        "That way wind flows past instead of making the deck twist and oscillate.",
        "To sum up, cables carry tension, towers carry compression, anchorages hold the ends.",
        "And stiffening keeps the deck from oscillating in the wind.",
        "Alright, any questions on suspension bridges?",
        "Okay, that's it for today, see you next time.",
    ]

    private static func request() -> QuizRequest {
        let step = 360.0 / Double(lines.count)
        let transcript = lines.enumerated().map { index, text in
            TranscriptSegment(start: Double(index) * step, end: Double(index) * step + step - 0.5, text: text, source: .leccap)
        }
        return QuizRequest(
            recordingID: 999_001,
            title: "Made-up Engineering · Lecture 01 · Trusses and Suspension Bridges",
            transcript: transcript,
            slideTimes: [SlideTime(number: 1, seconds: 0), SlideTime(number: 2, seconds: 191), SlideTime(number: 3, seconds: 352)]
        )
    }

    @Test("writes questions with Haiku and grades a partial answer")
    func writeAndGrade() async throws {
        let request = Self.request()
        let quiz = try await ClaudeQuizWriter(model: .haiku, timeout: 300).writeQuiz(for: request)
        for checkpoint in quiz.checkpoints {
            print("[live] \(checkpoint.id) at \(checkpoint.time): \(checkpoint.question) | key points: \(checkpoint.keyPoints)")
        }
        let first = try #require(quiz.checkpoints.first)
        #expect(first.keyPoints.count >= 1)

        let excerpt = quizExcerpt(of: request.transcript, from: first.coversFrom, to: first.time)
        let feedback = try await ClaudeQuizGrader().grade(
            "It has something to do with triangles.", to: first, excerpt: excerpt, earlier: []
        )
        print("[live] grade: \(feedback.verdict.rawValue): \(feedback.feedback)")
        #expect(feedback.verdict != .sufficient)
        #expect(!feedback.feedback.isEmpty)
    }
}
