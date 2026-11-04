import Foundation
import LecternCore
import Testing
@testable import LecternLeccap

@Test func productBuildsMP4URLAndFrameAndLayout() throws {
    let info = try parseProduct(fixtureData("product.json"))
    #expect(info.mp4URL == URL(string: "https://s3.amazonaws.com/leccap.example.invalid/media/testsitekey0000000/1700000000-000-O-c0-13.mp4"))
    #expect(info.frameSize == Size(width: 1920, height: 800))
    #expect(info.videoRect == Rect(x: 0, y: 0, w: 640, h: 480))
    #expect(info.slidesRect == Rect(x: 640, y: 0, w: 1280, h: 800))
}

@Test func productReadsLayoutSentAsStrings() throws {
    // The real API quotes these numbers; the fixture doesn't.
    let fixture = String(decoding: try fixtureData("product.json"), as: UTF8.self)
    let quoted = fixture.replacing(/("movie_exported_[a-z_]+": )(\d+(?:\.\d+)?)/) { "\($0.1)\"\($0.2)\"" }
    #expect(quoted != fixture)
    let info = try parseProduct(Data(quoted.utf8))
    #expect(info.frameSize == Size(width: 1920, height: 800))
    #expect(info.videoRect == Rect(x: 0, y: 0, w: 640, h: 480))
    #expect(info.slidesRect == Rect(x: 640, y: 0, w: 1280, h: 800))
}

@Test func productTurnsCaptionLineBreaksIntoSpaces() throws {
    let fixture = String(decoding: try fixtureData("product.json"), as: UTF8.self)
    let tagged = fixture
        .replacing("Can I ask you a question?", with: "Can I ask<br />you a<br/>question? <BR /> Yes")
    let info = try parseProduct(Data(tagged.utf8))
    #expect(info.captions[0].text == "Can I ask you a question? Yes")
}

@Test func productReadsSlideTimes() throws {
    let info = try parseProduct(fixtureData("product.json"))
    #expect(info.slideTimes == [
        SlideTime(number: 0, seconds: 0),
        SlideTime(number: 8, seconds: 33),
        SlideTime(number: 9, seconds: 37),
        SlideTime(number: 25, seconds: 101),
        SlideTime(number: 30, seconds: 120),
    ])
}

@Test func productReadsWhiteboardFromWritingSurface() throws {
    let info = try parseProduct(fixtureData("product.json"))
    #expect(info.whiteboard.count == 5)
    #expect(info.whiteboard[0] == WhiteboardImage(file: "a1-0.jpg", seconds: 0))
    #expect(info.whiteboard[1] == WhiteboardImage(file: "a1-1.jpg", seconds: 5))
    #expect(info.whiteboard[4] == WhiteboardImage(file: "a1-4.jpg", seconds: 118))
    #expect(info.whiteboardFolder == URL(string: "https://s3.amazonaws.com/leccap.example.invalid/media/testsitekey0000000/1700000000-000-O-c0-tok12345/"))
}

@Test func productReadsShowWhiteboardFromInfo() throws {
    // Both fixtures say Leccap hides the whiteboard by default.
    #expect(try parseProduct(fixtureData("product.json")).showWhiteboard == false)
    #expect(try parseProduct(fixtureData("product-captions-pending.json")).showWhiteboard == false)
}

@Test func productShowsWhiteboardWhenLeccapSaysSo() throws {
    let fixture = String(decoding: try fixtureData("product.json"), as: UTF8.self)
    let shown = fixture.replacing("\"showWhiteboard\": false", with: "\"showWhiteboard\": true")
    #expect(shown != fixture)
    #expect(try parseProduct(Data(shown.utf8)).showWhiteboard)
}

@Test func productWithoutShowWhiteboardHidesIt() throws {
    let fixture = String(decoding: try fixtureData("product.json"), as: UTF8.self)
    let missing = fixture.replacing(/,\s*"showWhiteboard": false/, with: "")
    #expect(missing != fixture)
    #expect(try parseProduct(Data(missing.utf8)).showWhiteboard == false)
}

@Test func productKeepsCaptionsInOrderIncludingRepeats() throws {
    let info = try parseProduct(fixtureData("product.json"))
    #expect(info.captions.count == 7)
    #expect(info.captions[0] == Caption(start: 0, end: 2.1, text: "Can I ask you a question?"))
    #expect(info.captions[1] == Caption(start: 2.1, end: 4.2, text: "Can I ask you a question?"))
    #expect(info.captions[2] == Caption(start: 4.2, end: 6.3, text: "Can I ask you a question?"))
    #expect(info.captions[4] == Caption(start: 32.5, end: 37.0, text: "Today we talk about MangoDB and the relational model."))
}

@Test func productWithPendingCaptionsHasNoWhiteboardOrCaptions() throws {
    let info = try parseProduct(fixtureData("product-captions-pending.json"))
    #expect(info.captions.isEmpty)
    #expect(info.whiteboard.isEmpty)
    #expect(info.whiteboardFolder == nil)
    #expect(info.slidesRect == Rect(x: 640, y: 0, w: 1280, h: 800))
    #expect(info.slideTimes.count == 5)
}

@Test func layoutRectsNeedThePresentFlag() throws {
    let json = """
    {"sitekey": "testsitekey0000000", "mediaPrefix": "//s3.amazonaws.com/leccap.example.invalid/media/",
     "info": {"products": [{"movie_exported_name": "FAKE-1", "movie_exported_width": 1920, "movie_exported_height": 800,
       "movie_exported_video_present": 0, "movie_exported_video_left": 0, "movie_exported_video_top": 0,
       "movie_exported_video_width": 640, "movie_exported_video_height": 480,
       "movie_exported_slides_present": 1, "movie_exported_slides_left": 640, "movie_exported_slides_top": 0,
       "movie_exported_slides_width": 1280, "movie_exported_slides_height": 800}]}}
    """
    let info = try parseProduct(Data(json.utf8))
    #expect(info.videoRect == nil)
    #expect(info.slidesRect == Rect(x: 640, y: 0, w: 1280, h: 800))
    #expect(info.slideTimes.isEmpty)
    #expect(info.captions.isEmpty)
}

@Test func productWithoutMediaThrows() throws {
    let json = #"{"sitekey": "testsitekey0000000", "mediaPrefix": "//s3.amazonaws.com/leccap.example.invalid/media/", "info": {"products": []}}"#
    #expect(throws: LeccapParseError.missingProduct) {
        try parseProduct(Data(json.utf8))
    }
}
