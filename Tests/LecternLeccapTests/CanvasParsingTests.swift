import Foundation
import Testing
@testable import LecternLeccap

@Test func canvasCoursesKeepCodeIdAndTrimmedTerm() throws {
    let courses = try parseCanvasCourses(fixtureData("canvas-courses.json"))
    #expect(courses.count == 5)
    #expect(courses[0] == CanvasCourse(id: 100_001, code: "TEST 101 FA 2026", termName: "Fall 2026"))
    #expect(courses[1].code == "TEST 202 001 FA 2026")
    #expect(courses[3] == CanvasCourse(id: 100_004, code: "OLD 100 600 WN 2026", termName: "Winter 2026"))
    #expect(courses[4].termName == "No Term")
}

@Test func canvasCoursesWithoutPrefixOrTerm() throws {
    let json = #"[{"id": 7, "course_code": "TEST 303", "term": {"name": "  Fall 2026  "}}, {"id": 8, "course_code": "TEST 304", "term": null}]"#
    let courses = try parseCanvasCourses(Data(json.utf8))
    #expect(courses == [
        CanvasCourse(id: 7, code: "TEST 303", termName: "Fall 2026"),
        CanvasCourse(id: 8, code: "TEST 304", termName: nil),
    ])
}

@Test func canvasCoursesRejectSignInPage() throws {
    let data = try fixtureData("okta-redirect.html")
    #expect(throws: (any Error).self) {
        try parseCanvasCourses(data)
    }
}

@Test func findsLectureRecordingsTool() throws {
    let path = try findRecordingsTool(tabsData: fixtureData("canvas-tabs-with-recordings.json"))
    #expect(path == "/courses/100001/external_tools/1262")
}

@Test func courseWithoutRecordingsToolHasNoPath() throws {
    let path = try findRecordingsTool(tabsData: fixtureData("canvas-tabs-without-recordings.json"))
    #expect(path == nil)
}

@Test func recordingsToolMatchesLabelAnyID() throws {
    let json = #"[{"id": "context_external_tool_99", "label": " lecture recordings ", "type": "external", "html_url": "/courses/5/external_tools/99"}]"#
    let path = try findRecordingsTool(tabsData: Data(json.utf8))
    #expect(path == "/courses/5/external_tools/99")
}
