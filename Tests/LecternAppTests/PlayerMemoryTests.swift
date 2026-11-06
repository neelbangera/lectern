import Foundation
import LecternCore
import Testing
@testable import LecternApp
@testable import LecternPlayer

/// Playback info with no video panels and a whiteboard. `showWhiteboard` is Leccap's setting.
private func lecture(showWhiteboard: Bool) -> PlaybackInfo {
    var info = PlaybackInfo(
        mp4URL: URL(fileURLWithPath: "/nonexistent.mp4"),
        frameSize: Size(width: 1920, height: 800),
        videoRect: nil,
        slidesRect: nil
    )
    // No folder, so the store never fetches an image.
    info.whiteboard = [WhiteboardImage(file: "a1-0.jpg", seconds: 0)]
    info.showWhiteboard = showWhiteboard
    return info
}

/// A model for one recording of a course, remembering in the throwaway defaults.
@MainActor
private func openRecording(
    _ defaults: UserDefaults,
    course: Int,
    recording: Int,
    showWhiteboard: Bool = true,
    transcript: [TranscriptSegment] = []
) -> PlayerModel {
    PlayerModel(
        title: "Fake",
        info: lecture(showWhiteboard: showWhiteboard),
        transcript: transcript,
        memory: PlayerMemory(defaults: defaults, courseID: course, recordingID: recording)
    )
}

@MainActor
@Test func aSavedLayoutOpensAnotherRecordingOfTheCourse() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let first = openRecording(throwaway.defaults, course: 1, recording: 10)
    defer { first.stop() }
    first.layout.toggle(.camera)
    first.layout.big = .whiteboard
    first.layout.bigShare = 0.4
    first.layout.transcriptShare = 0.3
    first.layout.sideShare = 0.6

    let second = openRecording(throwaway.defaults, course: 1, recording: 11)
    defer { second.stop() }
    #expect(second.layout == first.layout)
    #expect(second.layout.big == .whiteboard)
    #expect(!second.layout.visible.contains(.camera))
}

@MainActor
@Test func aSavedLayoutStaysWithItsCourse() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let saved = openRecording(throwaway.defaults, course: 1, recording: 10)
    defer { saved.stop() }
    saved.layout.toggle(.camera)

    let otherCourse = openRecording(throwaway.defaults, course: 2, recording: 20)
    defer { otherCourse.stop() }
    #expect(otherCourse.layout == PlayerLayout())
}

@MainActor
@Test func aSavedLayoutWinsOverLeccapHidingTheWhiteboard() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let first = openRecording(throwaway.defaults, course: 1, recording: 10, showWhiteboard: false)
    defer { first.stop() }
    // Nothing is saved yet, so Leccap's default applies.
    #expect(!first.layout.visible.contains(.whiteboard))
    first.layout.toggle(.whiteboard)

    let second = openRecording(throwaway.defaults, course: 1, recording: 11, showWhiteboard: false)
    defer { second.stop() }
    #expect(second.layout.visible.contains(.whiteboard))
}

@MainActor
@Test func thePlaybackPositionOpensWhereTheViewerLeftOff() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let segments = [0.0, 10, 20].map { TranscriptSegment(start: $0, text: "line", source: .leccap) }
    let first = openRecording(throwaway.defaults, course: 1, recording: 10, transcript: segments)
    first.seek(to: 15)
    first.stop()

    let second = openRecording(throwaway.defaults, course: 1, recording: 10, transcript: segments)
    defer { second.stop() }
    #expect(second.currentTime == 15)
    #expect(second.currentSegment == 1)

    // Each recording keeps its own position.
    let another = openRecording(throwaway.defaults, course: 1, recording: 11, transcript: segments)
    defer { another.stop() }
    #expect(another.currentTime == 0)
}

@MainActor
@Test func aSeekReplacesTheSavedPosition() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let first = openRecording(throwaway.defaults, course: 1, recording: 10)
    first.seek(to: 15)
    first.stop()

    let second = openRecording(throwaway.defaults, course: 1, recording: 10)
    second.seek(to: 3)
    second.stop()

    let third = openRecording(throwaway.defaults, course: 1, recording: 10)
    defer { third.stop() }
    #expect(third.currentTime == 3)
}

@MainActor
@Test func theCaptionStyleCarriesToEveryCourse() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let first = openRecording(throwaway.defaults, course: 1, recording: 10)
    defer { first.stop() }
    #expect(first.captionStyle == CaptionStyle())
    first.captionStyle.size = .extraLarge
    first.captionStyle.typeface = .serif
    first.captionStyle.position = .top
    first.captionStyle.isOn = false

    let other = openRecording(throwaway.defaults, course: 2, recording: 20)
    defer { other.stop() }
    #expect(other.captionStyle == first.captionStyle)
}

@MainActor
@Test func anOpenedTranscriptStaysOpenForEveryRecording() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let first = openRecording(throwaway.defaults, course: 1, recording: 10)
    defer { first.stop() }
    #expect(!first.showsTranscript)
    first.showsTranscript = true

    let other = openRecording(throwaway.defaults, course: 2, recording: 20)
    defer { other.stop() }
    #expect(other.showsTranscript)
}
