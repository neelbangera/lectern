import Foundation
import LecternCore
import Testing
@testable import LecternLeccap

@Test func canvasCourseListReadsTwoPagesAsOne() async throws {
    var pages = try fixturePages(toolCourses: [100001, 100002])
    pages.removeValue(forKey: "/api/v1/courses")
    pages["/api/v1/courses?page=1"] = coursePage(
        [canvasEntry(id: 100001, code: "TEST 101 FA 2026", term: "Fall 2026")] + filler(from: 200_000, count: 49)
    )
    pages["/api/v1/courses?page=2"] = coursePage(
        [canvasEntry(id: 100002, code: "TEST 202 001 FA 2026", term: "Fall 2026")]
    )
    let session = FakeSession(pages: pages)
    let store = FakeStore()

    _ = try await makeDiscovery(session: session, store: store).discover()

    let paths = await session.requestedPaths
    #expect(paths.filter { $0 == "/api/v1/courses" }.count == 2)
    #expect(paths.contains("/api/v1/courses/100001/tabs"))
    #expect(paths.contains("/api/v1/courses/100002/tabs"))
    let first = try #require(await store.course(id: 100001))
    #expect(first.code == "TEST 101")
    let second = try #require(await store.course(id: 100002))
    #expect(second.code == "TEST 202")
}

@Test func canvasCourseListStopsAtThePageCap() async throws {
    var pages = try fixturePages()
    pages.removeValue(forKey: "/api/v1/courses")
    // Every page in the cap is full, so the pass would keep asking. Page cap + 1 has no key, so asking for it fails the test.
    for page in 1...canvasCoursePageLimit {
        pages["/api/v1/courses?page=\(page)"] = coursePage(filler(from: 300_000 + page * 100, count: 50))
    }
    let session = FakeSession(pages: pages)
    let store = FakeStore()

    await #expect(throws: LeccapDiscoveryError.unexpectedResponse(step: "course list")) {
        try await makeDiscovery(session: session, store: store).discover()
    }

    let courseListRequests = await session.requestedPaths.filter { $0 == "/api/v1/courses" }.count
    #expect(courseListRequests == canvasCoursePageLimit)
}

/// One Canvas course-list entry, shaped as the fixture's entries are.
private func canvasEntry(id: Int, code: String, term: String?) -> String {
    let termField = term.map { #"{"name":"\#($0)"}"# } ?? "null"
    return #"{"id":\#(id),"course_code":"\#(code)","name":"\#(code)","term":\#(termField),"start_at":null}"#
}

/// Entries without a term. The pass skips each one before it asks for tabs.
private func filler(from start: Int, count: Int) -> [String] {
    (start..<start + count).map { canvasEntry(id: $0, code: "Filler \($0)", term: nil) }
}

/// A Canvas course-list page with the anti-hijacking prefix the real response has.
private func coursePage(_ entries: [String]) -> FetchedResponse {
    FetchedResponse(body: Data(("while(1);[" + entries.joined(separator: ",") + "]").utf8), finalURL: nil)
}
