import CoreGraphics
import Foundation
import LecternCore
import Testing
@testable import LecternApp
@testable import LecternPlayer

private let window = CGSize(width: 1200, height: 700)
private let everyPanel = Set(PanelKind.allCases)

private func playback(video: Rect?, slides: Rect?) -> PlaybackInfo {
    PlaybackInfo(
        mp4URL: URL(fileURLWithPath: "/nonexistent.mp4"),
        frameSize: Size(width: 1920, height: 800),
        videoRect: video,
        slidesRect: slides
    )
}

@Test func lookupFindsTheLastTimeAtOrBefore() {
    let times = [0.0, 5, 8, 8, 20]
    #expect(lastIndex(atOrBefore: -1, in: times) == nil)
    #expect(lastIndex(atOrBefore: 0, in: times) == 0)
    #expect(lastIndex(atOrBefore: 4.9, in: times) == 0)
    #expect(lastIndex(atOrBefore: 5, in: times) == 1)
    #expect(lastIndex(atOrBefore: 8, in: times) == 3)
    #expect(lastIndex(atOrBefore: 900, in: times) == 4)
    #expect(lastIndex(atOrBefore: 1, in: []) == nil)
}

@Test func clockTextHandlesHoursAndBadTimes() {
    #expect(clockText(0) == "0:00")
    #expect(clockText(245.9) == "4:05")
    #expect(clockText(3729) == "1:02:09")
    #expect(clockText(.nan) == "0:00")
    #expect(clockText(-3) == "0:00")
}

@Test func seekBarPlacesTimesAtTheKnobsCenter() {
    // A 424-point bar leaves 400 points of travel between the knob's two end positions.
    #expect(seekBarX(of: 0, end: 100, width: 424) == seekBarKnobInset)
    #expect(seekBarX(of: 25, end: 100, width: 424) == seekBarKnobInset + 100)
    #expect(seekBarX(of: 100, end: 100, width: 424) == 424 - seekBarKnobInset)
    #expect(seekBarX(of: 101, end: 100, width: 424) == nil)
    #expect(seekBarX(of: -1, end: 100, width: 424) == nil)
    #expect(seekBarX(of: .nan, end: 100, width: 424) == nil)
    #expect(seekBarX(of: 0, end: 0, width: 424) == nil)
}

@Test func regionsComeFromTheProductRectangles() throws {
    let regions = PanelRegions(playback(
        video: Rect(x: 0, y: 0, w: 640, h: 480),
        slides: Rect(x: 640, y: 0, w: 1280, h: 800)
    ))
    let camera = try #require(regions.camera)
    let slides = try #require(regions.slides)
    #expect(camera.normalized == Rect(x: 0, y: 0, w: 640.0 / 1920, h: 0.6))
    #expect(abs(camera.aspect - 4.0 / 3) < 0.0001)
    #expect(slides.normalized == Rect(x: 640.0 / 1920, y: 0, w: 1280.0 / 1920, h: 1))
    #expect(slides.aspect == 1.6)
}

@Test func aRecordingWithNoLayoutShowsItsWholeFrameAsCamera() {
    let regions = PanelRegions(playback(video: nil, slides: nil))
    #expect(regions.camera?.normalized == Rect(x: 0, y: 0, w: 1, h: 1))
    #expect(regions.slides == nil)
}

@Test func aSlidesOnlyRecordingHasNoCamera() {
    let regions = PanelRegions(playback(video: nil, slides: Rect(x: 640, y: 0, w: 1280, h: 800)))
    #expect(regions.camera == nil)
    #expect(regions.slides != nil)
}

@Test func placementLetterboxesAndShiftsTheFullFrameBehindTheClip() {
    // Crop: the top-left quarter of the frame, shown in a wider panel. Layer origins are bottom left.
    let region = PanelRegion(normalized: Rect(x: 0, y: 0, w: 0.5, h: 0.5), aspect: 2)
    let placed = CroppedVideoNSView.placement(of: region, in: CGSize(width: 400, height: 100))
    #expect(placed.clip == CGRect(x: 100, y: 0, width: 200, height: 100))
    #expect(placed.video == CGRect(x: 0, y: -100, width: 400, height: 200))
}

@Test func placementMovesLeftForACropOnTheRight() {
    let region = PanelRegion(normalized: Rect(x: 0.5, y: 0, w: 0.5, h: 1), aspect: 1)
    let placed = CroppedVideoNSView.placement(of: region, in: CGSize(width: 100, height: 100))
    #expect(placed.video == CGRect(x: -100, y: 0, width: 200, height: 100))
}

@Test func threePanelsPutTheBigOneLeftAndStackTheOthers() throws {
    let layout = PlayerLayout()
    let frames = layout.frames(in: window, available: everyPanel)
    let slides = try #require(frames.panels[.slides])
    let camera = try #require(frames.panels[.camera])
    let whiteboard = try #require(frames.panels[.whiteboard])
    #expect(slides.minX == 0)
    #expect(slides.height == window.height)
    #expect(camera.minX == whiteboard.minX)
    #expect(camera.maxY < whiteboard.minY)
    #expect(whiteboard.maxY == window.height)
    let transcript = try #require(frames.transcript)
    #expect(camera.maxX < transcript.minX)
    #expect(transcript.maxX == window.width)
    #expect(frames.sideDivider != nil)
}

@Test func aHiddenTranscriptGivesItsWidthToThePanels() throws {
    let frames = PlayerLayout().frames(in: window, available: everyPanel, showsTranscript: false)
    #expect(frames.transcript == nil)
    #expect(frames.transcriptDivider == nil)
    let side = try #require(frames.panels[.camera])
    #expect(side.maxX == window.width)
    #expect(try #require(frames.panels[.slides]).minX == 0)
}

@Test func makingAnotherPanelBigSwapsTheirPlaces() throws {
    var layout = PlayerLayout()
    let before = layout.frames(in: window, available: everyPanel)
    layout.big = .camera
    let after = layout.frames(in: window, available: everyPanel)
    #expect(after.panels[.camera] == before.panels[.slides])
    #expect(after.lead == .camera)
    #expect(try #require(after.panels[.slides]).minX > 0)
}

@Test func hidingABigPanelPromotesAnother() throws {
    var layout = PlayerLayout()
    layout.toggle(.slides)
    let frames = layout.frames(in: window, available: everyPanel)
    #expect(frames.panels[.slides] == nil)
    #expect(try #require(frames.panels[.camera]).minX == 0)
    #expect(frames.lead == .camera)
    #expect(frames.sideDivider == nil)
}

@Test func oneVisiblePanelFillsTheStage() {
    var layout = PlayerLayout()
    layout.visible = [.camera]
    let frames = layout.frames(in: window, available: everyPanel)
    #expect(frames.panels[.camera]?.height == window.height)
    #expect(frames.bigDivider == nil)
    #expect(frames.transcriptDivider != nil)
}

@Test func withNoPanelsTheTranscriptFillsTheWindow() {
    var layout = PlayerLayout()
    layout.visible = []
    let frames = layout.frames(in: window, available: everyPanel)
    #expect(frames.panels.isEmpty)
    #expect(frames.transcript == CGRect(origin: .zero, size: window))
    #expect(frames.transcriptDivider == nil)
}

@Test func aRecordingWithoutAWhiteboardNeverLaysOneOut() {
    let frames = PlayerLayout().frames(in: window, available: [.camera, .slides])
    #expect(frames.panels[.whiteboard] == nil)
    #expect(frames.sideDivider == nil)
}

@Test func draggingDividersStaysInRange() {
    var layout = PlayerLayout()
    layout.dragBigDivider(toX: -50, stageWidth: 800)
    #expect(layout.bigShare == PlayerLayout.shares.lowerBound)
    layout.dragTranscriptDivider(toX: 2000, width: 1200)
    #expect(layout.transcriptShare == PlayerLayout.shares.lowerBound)
    layout.dragSideDivider(toY: 350, height: 700)
    #expect(layout.sideShare == 0.5)
}

@Test func layoutSurvivesSaving() throws {
    var layout = PlayerLayout()
    layout.big = .whiteboard
    layout.visible = [.whiteboard, .camera]
    layout.bigShare = 0.4
    let restored = try JSONDecoder().decode(PlayerLayout.self, from: JSONEncoder().encode(layout))
    #expect(restored == layout)
}

@MainActor
@Test func modelReportsOnlyThePanelsARecordingHas() {
    let model = PlayerModel(
        title: "Fake",
        info: playback(video: Rect(x: 0, y: 0, w: 640, h: 480), slides: nil),
        transcript: []
    )
    defer { model.stop() }
    #expect(model.availablePanels == [.camera])
}

@MainActor
@Test func seekingMovesTheTranscriptAtOnce() {
    let segments = [0.0, 10, 20].map { TranscriptSegment(start: $0, text: "line", source: .leccap) }
    let model = PlayerModel(title: "Fake", info: playback(video: nil, slides: nil), transcript: segments)
    defer { model.stop() }
    #expect(model.currentSegment == 0)
    model.seek(to: 15)
    #expect(model.currentSegment == 1)
    #expect(model.currentTime == 15)
    model.seek(to: -4)
    #expect(model.currentSegment == 0)
}

@MainActor
@Test func captionShowsTheSpokenLineAndNothingInTheGaps() {
    let segments = [
        TranscriptSegment(start: 0, end: 4, text: "first", source: .leccap),
        TranscriptSegment(start: 10, text: "second", source: .leccap),
        TranscriptSegment(start: 20, text: "third", source: .leccap),
    ]
    let model = PlayerModel(title: "Fake", info: playback(video: nil, slides: nil), transcript: segments)
    defer { model.stop() }
    #expect(model.caption == "first")
    model.seek(to: 6)
    #expect(model.caption == nil)
    model.seek(to: 15)
    #expect(model.caption == "second")
    model.seek(to: 25)
    #expect(model.caption == "third")
    model.captionStyle.isOn = false
    #expect(model.caption == nil)
}

@MainActor
@Test func transcriptSearchAndTextCoverEverySegment() {
    let segments = [
        TranscriptSegment(start: 0, text: "Welcome to the course", source: .leccap),
        TranscriptSegment(start: 65, text: "A B-tree keeps keys sorted", source: .leccap),
        TranscriptSegment(start: 130, text: "b-trees again, café", source: .leccap),
    ]
    let model = PlayerModel(title: "FAKE 101 · Lecture 01", info: playback(video: nil, slides: nil), transcript: segments)
    defer { model.stop() }
    #expect(!model.showsTranscript)
    #expect(model.segments(matching: "B-TREE") == [1, 2])
    #expect(model.segments(matching: "cafe") == [2])
    #expect(model.segments(matching: "  ").isEmpty)
    #expect(model.transcriptText == """
    FAKE 101 · Lecture 01

    [0:00] Welcome to the course
    [1:05] A B-tree keeps keys sorted
    [2:10] b-trees again, café

    """)
    model.requestSearch()
    #expect(model.showsTranscript)
}

@MainActor
@Test func whiteboardStartsHiddenWhenLeccapHidesIt() {
    // No folder, so the store never fetches an image.
    var info = playback(video: nil, slides: nil)
    info.whiteboard = [WhiteboardImage(file: "a1-0.jpg", seconds: 0)]
    let hidden = PlayerModel(title: "Fake", info: info, transcript: [])
    defer { hidden.stop() }
    #expect(!hidden.layout.visible.contains(.whiteboard))
    #expect(hidden.availablePanels.contains(.whiteboard))

    info.showWhiteboard = true
    let shown = PlayerModel(title: "Fake", info: info, transcript: [])
    defer { shown.stop() }
    #expect(shown.layout.visible.contains(.whiteboard))
}

@MainActor
@Test func transcriptLabelSaysTemporaryOrFinal() {
    let segments = [TranscriptSegment(start: 0, text: "line", source: .parakeet)]
    let info = playback(video: nil, slides: nil)
    let temporaryModel = PlayerModel(title: "Fake", info: info, transcript: segments, transcriptState: .temporary)
    defer { temporaryModel.stop() }
    #expect(temporaryModel.transcriptLabel == "Temporary")

    let finalModel = PlayerModel(title: "Fake", info: info, transcript: segments, transcriptState: .final)
    defer { finalModel.stop() }
    #expect(finalModel.transcriptLabel == "Final")

    let rawModel = PlayerModel(title: "Fake", info: info, transcript: segments)
    defer { rawModel.stop() }
    #expect(rawModel.transcriptLabel == nil)
}

@Test func testLectureLoadsFromAConfig() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let fixture = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Fixtures/product.json")
    let config = folder.appending(path: "lecture.json")
    let body: [String: String] = ["title": "Fake", "videoURL": "https://example.invalid/fake.mp4", "product": fixture.path]
    try JSONEncoder().encode(body).write(to: config)

    let lecture = try DevelopmentLecture.load(from: config)
    #expect(lecture.title == "Fake")
    #expect(lecture.info.mp4URL == URL(string: "https://example.invalid/fake.mp4"))
    #expect(lecture.transcript.count == 7)
    #expect(lecture.transcript[0].source == .leccap)
}

@Test func testLectureErrorsLeaveTheURLOut() {
    let missing = URL(fileURLWithPath: "/nonexistent/lecture.json")
    #expect(throws: DevelopmentLectureError.self) { try DevelopmentLecture.load(from: missing) }
}
