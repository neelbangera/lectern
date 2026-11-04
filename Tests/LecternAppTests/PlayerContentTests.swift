import Foundation
import LecternCore
import LecternLibrary
import Testing
@testable import LecternApp
@testable import LecternPlayer

/// Background work that plays one fake recording and does nothing else. It answers playback with `info`.
@MainActor
final class PlaybackOnlyBackground: BackgroundWork {
    let info: PlaybackInfo

    init(info: PlaybackInfo) {
        self.info = info
    }

    func start(database: LocalDatabase, signedIn: Set<SignInService>, library: URL?) async {}
    func setSignedIn(_ signedIn: Bool, service: SignInService) {}
    func setLibrary(_ checkout: URL?) {}
    func coursesChanged() {}
    func refresh() {}
    func publishWritten(_ paths: [String]) async {}

    func playbackInfo(recordingID: Int) async throws -> PlaybackInfo {
        info
    }

    func updates() -> AsyncStream<Void> {
        AsyncStream { $0.finish() }
    }
}

@MainActor
@Test func aRealRecordingsPlayerGetsItsTranscriptState() async throws {
    let folder = try makeTemporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let path = folder.appending(path: "lectern.sqlite").path
    let database = try LocalDatabase(path: path)
    try database.upsertCourse(fakeCourse(id: 1))
    var recording = fakeLectureRecording(id: 7)
    recording.transcriptState = .temporary
    try database.upsertRecordings([recording])

    let info = PlaybackInfo(
        mp4URL: URL(fileURLWithPath: "/nonexistent.mp4"),
        frameSize: Size(width: 1920, height: 800),
        videoRect: nil,
        slidesRect: nil
    )
    let (model, defaults) = makeTestModel(databasePath: path, background: PlaybackOnlyBackground(info: info))
    defer { defaults.remove() }

    let content = try await model.playerContent(recordingID: 7)
    #expect(content.transcriptState == .temporary)

    // The window builds its player from the same values.
    let player = PlayerModel(
        title: content.title, info: content.info, transcript: content.transcript,
        transcriptState: content.transcriptState, memory: content.memory
    )
    defer { player.stop() }
    #expect(player.transcriptLabel == "Temporary")
}
