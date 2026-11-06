import Foundation
import LecternCore
import Testing
@testable import LecternApp
@testable import LecternPlayer

/// Playback info with no video panels. The model only needs a URL to build its player.
private func speedLecture() -> PlaybackInfo {
    PlaybackInfo(
        mp4URL: URL(fileURLWithPath: "/nonexistent.mp4"),
        frameSize: Size(width: 1920, height: 800),
        videoRect: nil,
        slidesRect: nil
    )
}

/// A model for one recording of a course, remembering in the throwaway defaults.
@MainActor
private func openSpeedRecording(_ defaults: UserDefaults, course: Int, recording: Int) -> PlayerModel {
    PlayerModel(
        title: "Fake",
        info: speedLecture(),
        transcript: [],
        memory: PlayerMemory(defaults: defaults, courseID: course, recordingID: recording)
    )
}

@Test func theSpeedChoicesRunFromNormalToThreeTimes() {
    #expect(PlayerModel.speeds == [1, 1.25, 1.5, 1.75, 2, 2.5, 3])
}

@Test func speedStepsOneChoiceUpAndDown() {
    #expect(PlayerModel.speed(after: 1, steppingBy: 1) == 1.25)
    #expect(PlayerModel.speed(after: 1.25, steppingBy: 1) == 1.5)
    #expect(PlayerModel.speed(after: 1.75, steppingBy: 1) == 2)
    #expect(PlayerModel.speed(after: 2, steppingBy: 1) == 2.5)
    #expect(PlayerModel.speed(after: 2.5, steppingBy: -1) == 2)
    #expect(PlayerModel.speed(after: 2, steppingBy: -1) == 1.75)
}

@Test func speedStopsAtTheSlowestAndFastestChoices() {
    #expect(PlayerModel.speed(after: 1, steppingBy: -1) == 1)
    #expect(PlayerModel.speed(after: 3, steppingBy: 1) == 3)
    #expect(PlayerModel.speed(after: 2.5, steppingBy: 1) == 3)
    // Several steps at once clamp the same way.
    #expect(PlayerModel.speed(after: 1.25, steppingBy: -5) == 1)
    #expect(PlayerModel.speed(after: 1.25, steppingBy: 10) == 3)
}

@Test func speedStepsFromTheNearestChoiceWhenNotOnOne() {
    // 1.6 is nearest 1.5, so one step up is 1.75 and one step down is 1.25.
    #expect(PlayerModel.speed(after: 1.6, steppingBy: 1) == 1.75)
    #expect(PlayerModel.speed(after: 1.6, steppingBy: -1) == 1.25)
}

@MainActor
@Test func aSpeedChosenForACourseOpensAnotherRecordingOfIt() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let first = openSpeedRecording(throwaway.defaults, course: 1, recording: 10)
    defer { first.stop() }
    first.setSpeed(1.75)
    #expect(first.speedNote == "1.75×")
    #expect(PlayerMemory.savedSpeed(courseID: 1, defaults: throwaway.defaults) == 1.75)

    let second = openSpeedRecording(throwaway.defaults, course: 1, recording: 11)
    defer { second.stop() }
    #expect(second.speed == 1.75)
    #expect(second.player.defaultRate == 1.75)
}

@MainActor
@Test func aSpeedStaysWithItsCourse() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let first = openSpeedRecording(throwaway.defaults, course: 1, recording: 10)
    defer { first.stop() }
    first.setSpeed(2.5)

    let other = openSpeedRecording(throwaway.defaults, course: 2, recording: 20)
    defer { other.stop() }
    #expect(other.speed == 1)
    #expect(other.player.defaultRate == 1)
    #expect(PlayerMemory.savedSpeed(courseID: 3, defaults: throwaway.defaults) == nil)
}

@MainActor
@Test func choosingTheSameSpeedAgainShowsNoNote() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    let model = openSpeedRecording(throwaway.defaults, course: 1, recording: 10)
    defer { model.stop() }
    model.setSpeed(1)
    #expect(model.speedNote == nil)
}

@MainActor
@Test func aSavedSpeedThatIsNotAChoiceIsIgnored() {
    let throwaway = ThrowawayDefaults()
    defer { throwaway.remove() }
    throwaway.defaults.set(4.0, forKey: "playerSpeed.course.1")
    #expect(PlayerMemory.savedSpeed(courseID: 1, defaults: throwaway.defaults) == nil)

    let model = openSpeedRecording(throwaway.defaults, course: 1, recording: 10)
    defer { model.stop() }
    #expect(model.speed == 1)
}
