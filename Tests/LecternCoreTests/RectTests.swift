import Foundation
import Testing
@testable import LecternCore

@Test func rectNormalizesToFrame() throws {
    let rect = Rect(x: 640, y: 0, w: 1280, h: 800)
    let normalized = try #require(rect.normalized(in: Size(width: 1920, height: 800)))
    #expect(normalized == Rect(x: 1.0 / 3.0, y: 0, w: 2.0 / 3.0, h: 1))
}

@Test func rectDoesNotNormalizeInEmptyFrame() {
    let rect = Rect(x: 10, y: 10, w: 10, h: 10)
    #expect(rect.normalized(in: Size(width: 0, height: 800)) == nil)
    #expect(rect.normalized(in: Size(width: 1920, height: 0)) == nil)
}

