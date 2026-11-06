import Foundation
import LecternCore
import Testing
@testable import LecternApp
@testable import LecternPlayer

/// Playback info with no video panels. The model only needs a URL to build its player.
private func swapLecture() -> PlaybackInfo {
    PlaybackInfo(
        mp4URL: URL(fileURLWithPath: "/nonexistent.mp4"),
        frameSize: Size(width: 1920, height: 800),
        videoRect: nil,
        slidesRect: nil
    )
}

/// One segment per start time, with fake text.
private func swapSegments(at starts: [Double], _ word: String) -> [TranscriptSegment] {
    starts.enumerated().map { index, start in
        TranscriptSegment(start: start, text: "\(word) \(index)", source: .parakeet)
    }
}

@MainActor
@Test func replacingTheTranscriptKeepsThePositionAndPicksTheCurrentLine() {
    let model = PlayerModel(
        title: "Fake", info: swapLecture(),
        transcript: swapSegments(at: [0, 10, 20], "temporary"), transcriptState: .temporary
    )
    defer { model.stop() }
    model.seek(to: 15)
    #expect(model.currentSegment == 1)

    // The final transcript splits the lines differently. At 15 s the line starting at 14 s is current.
    model.replaceTranscript(swapSegments(at: [0, 5, 14, 30], "final"), state: .final)

    #expect(model.currentTime == 15)
    #expect(model.currentSegment == 2)
    #expect(model.transcript.count == 4)
    #expect(model.transcriptLabel == "Final")
}

@MainActor
@Test func replacingTheTranscriptPicksTheLineAtTheSameTimeBeforeAndAfterTheSwap() {
    let model = PlayerModel(
        title: "Fake", info: swapLecture(),
        transcript: swapSegments(at: [0, 10, 20], "temporary"), transcriptState: .temporary
    )
    defer { model.stop() }
    model.seek(to: 4)
    #expect(model.currentSegment == 0)

    model.replaceTranscript(swapSegments(at: [0, 5, 14, 30], "final"), state: .final)
    #expect(model.currentTime == 4)
    #expect(model.currentSegment == 0)

    // A seek after the swap follows the new lines.
    model.seek(to: 31)
    #expect(model.currentSegment == 3)
}

@MainActor
@Test func replacingWithNoLinesClearsTheCurrentLineAndKeepsTheTime() {
    let model = PlayerModel(
        title: "Fake", info: swapLecture(),
        transcript: swapSegments(at: [0, 10], "temporary"), transcriptState: .temporary
    )
    defer { model.stop() }
    model.seek(to: 12)
    #expect(model.currentSegment == 1)

    model.replaceTranscript([], state: .none)

    #expect(model.currentTime == 12)
    #expect(model.currentSegment == nil)
    #expect(model.transcriptLabel == nil)
}
