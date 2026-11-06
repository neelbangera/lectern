import CoreGraphics
import Foundation
import LecternCore
import Testing
@testable import LecternApp
@testable import LecternPlayer

private let window = CGSize(width: 1200, height: 700)

/// Playback info with a camera, slides, and a whiteboard, or with no panels at all when `bare` is true.
private func lecture(bare: Bool = false) -> PlaybackInfo {
    var info = PlaybackInfo(
        mp4URL: URL(fileURLWithPath: "/nonexistent.mp4"),
        frameSize: Size(width: 1920, height: 800),
        videoRect: bare ? nil : Rect(x: 0, y: 0, w: 640, h: 480),
        // A slides rect with no height has no picture. With a slides rect there's no whole-frame camera, so this leaves no panels.
        slidesRect: bare ? Rect(x: 0, y: 0, w: 0, h: 0) : Rect(x: 640, y: 0, w: 1280, h: 800)
    )
    if !bare {
        // No folder, so the store never fetches an image.
        info.whiteboard = [WhiteboardImage(file: "a1-0.jpg", seconds: 0)]
        info.showWhiteboard = true
    }
    return info
}

/// A model for one recording of a course, remembering in the given defaults.
@MainActor
private func openRecording(_ defaults: UserDefaults, course: Int, recording: Int, bare: Bool = false) -> PlayerModel {
    PlayerModel(
        title: "Fake",
        info: lecture(bare: bare),
        transcript: [],
        memory: PlayerMemory(defaults: defaults, courseID: course, recordingID: recording)
    )
}

@MainActor
@Test func focusShowsTheBigPanelAndLeavingRestoresTheLayout() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let model = openRecording(throwaway.defaults, course: 1, recording: 10)
    defer { model.stop() }
    model.layout.toggle(.camera)
    model.showsTranscript = true
    let layout = model.layout
    let frames = model.frames(in: window)
    let saved = PlayerMemory(defaults: throwaway.defaults, courseID: 1, recordingID: 10).savedLayout()
    #expect(frames.transcript != nil)

    model.toggleFocus()
    #expect(model.isFocused)
    #expect(model.focusedPanel == .slides)
    let focused = model.frames(in: window)
    #expect(Set(focused.panels.keys) == [.slides])
    #expect(focused.panels[.slides] == CGRect(origin: .zero, size: window))
    #expect(focused.transcript == nil)
    // Focus is not saved, so the course's saved layout is the same as before.
    #expect(model.layout == layout)
    #expect(PlayerMemory(defaults: throwaway.defaults, courseID: 1, recordingID: 10).savedLayout() == saved)

    model.toggleFocus()
    #expect(!model.isFocused)
    #expect(model.layout == layout)
    #expect(model.frames(in: window) == frames)

    // A reopened recording doesn't start in focus, and its layout is the one that was left.
    let reopened = openRecording(throwaway.defaults, course: 1, recording: 11)
    defer { reopened.stop() }
    #expect(!reopened.isFocused)
    #expect(reopened.layout == layout)
    #expect(reopened.frames(in: window) == frames)
}

@MainActor
@Test func aRecordingWithNoPanelsCannotFocus() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let model = openRecording(throwaway.defaults, course: 1, recording: 10, bare: true)
    defer { model.stop() }
    #expect(model.availablePanels.isEmpty)
    #expect(!model.canFocus)
    model.toggleFocus()
    #expect(!model.isFocused)
}

@MainActor
@Test func openingTheSearchLeavesFocus() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let model = openRecording(throwaway.defaults, course: 1, recording: 10)
    defer { model.stop() }
    model.toggleFocus()
    #expect(model.isFocused)
    model.requestSearch()
    #expect(!model.isFocused)
    #expect(model.showsTranscript)
}

@MainActor
@Test func aVolumeChosenOnceOpensEveryRecording() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let first = openRecording(throwaway.defaults, course: 1, recording: 10)
    defer { first.stop() }
    first.setVolume(0.4)
    #expect(first.volume == 0.4)
    #expect(first.player.volume == 0.4)
    #expect(PlayerMemory(defaults: throwaway.defaults, courseID: 1, recordingID: 10).savedVolume() == 0.4)

    let second = openRecording(throwaway.defaults, course: 2, recording: 20)
    defer { second.stop() }
    #expect(second.volume == 0.4)
    #expect(second.player.volume == 0.4)
}

@MainActor
@Test func aVolumeOutsideZeroToOneIsClamped() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let model = openRecording(throwaway.defaults, course: 1, recording: 10)
    defer { model.stop() }
    model.setVolume(1.5)
    #expect(model.volume == 1)
    model.setVolume(-1)
    #expect(model.volume == 0)
    #expect(PlayerMemory(defaults: throwaway.defaults, courseID: 1, recordingID: 10).savedVolume() == 0)

    throwaway.defaults.set(2.0, forKey: "playerVolume")
    let restored = openRecording(throwaway.defaults, course: 1, recording: 11)
    defer { restored.stop() }
    #expect(restored.volume == 1)
}

@MainActor
@Test func muteKeepsTheVolumeAndIsNotSaved() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let model = openRecording(throwaway.defaults, course: 1, recording: 10)
    defer { model.stop() }
    model.setVolume(0.6)

    model.toggleMute()
    #expect(model.isMuted)
    #expect(model.player.isMuted)
    #expect(model.volume == 0.6)

    model.toggleMute()
    #expect(!model.isMuted)
    #expect(!model.player.isMuted)
    #expect(model.volume == 0.6)

    model.toggleMute()
    let reopened = openRecording(throwaway.defaults, course: 1, recording: 11)
    defer { reopened.stop() }
    #expect(!reopened.isMuted)
    #expect(reopened.volume == 0.6)

    // A volume above zero unmutes.
    model.setVolume(0.3)
    #expect(!model.isMuted)
    #expect(!model.player.isMuted)
}
