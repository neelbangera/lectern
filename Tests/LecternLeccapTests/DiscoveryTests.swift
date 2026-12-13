import Foundation
import LecternCore
import Testing
@testable import LecternLeccap

@Test func firstContactSavesRecordingsAndLearnsSitekey() async throws {
    let session = FakeSession(pages: try fixturePages())
    let store = FakeStore(courses: [courseRow(sitekey: "", followed: true)])

    let found = try await makeDiscovery(session: session, store: store).discover()

    #expect(found.count == 9)
    let paths = await session.requestedPaths
    #expect(paths.starts(with: ["/api/v1/courses", "/api/v1/courses/100001/tabs", toolPath101, productPath]))
    let course = try #require(await store.course(id: 100001))
    #expect(course.sitekey == fixtureSitekey)
    #expect(course.code == "TEST 101")
    #expect(course.slug == "test101")
    #expect(course.termSlug == "fall-2026")
    #expect(course.isFollowed)
}

@Test func recordingsAndSectionsFollowTheNamingRules() async throws {
    let session = FakeSession(pages: try fixturePages())
    let store = FakeStore(courses: [courseRow(sitekey: "", followed: true)])

    _ = try await makeDiscovery(session: session, store: store).discover()

    let lecture = try #require(await store.savedRecording(id: 1))
    #expect(lecture.courseID == 100001)
    #expect(lecture.kind == .lecture)
    #expect(lecture.section == "001")
    #expect(lecture.number == 1)
    #expect(lecture.topic == "Intro")
    #expect(lecture.isJunk == false)
    let junk = try #require(await store.savedRecording(id: 3))
    #expect(junk.isJunk)
    #expect(junk.number == nil)
    let course = try #require(await store.course(id: 100001))
    #expect(course.sections == [
        CourseSection(
            number: "001", kind: .lecture,
            usualWeekdays: [.tuesday, .thursday], usualStart: ClockTime(hour: 16, minute: 29)
        ),
        CourseSection(
            number: "012", kind: .discussion,
            usualWeekdays: [.friday], usualStart: ClockTime(hour: 12, minute: 29)
        ),
    ])
}

@Test func secondPassFindsNothingNewAndFetchesOnlyTheSitePage() async throws {
    let session = FakeSession(pages: try fixturePages())
    let store = FakeStore(courses: [courseRow(sitekey: "", followed: true)])
    let discovery = makeDiscovery(session: session, store: store)
    _ = try await discovery.discover()
    let before = await session.requestedPaths.count

    let second = try await discovery.discover()

    #expect(second.isEmpty)
    let paths = Array(await session.requestedPaths.dropFirst(before))
    #expect(paths == [
        "/api/v1/courses", sitePath,
        "/api/v1/courses/100002/tabs", "/api/v1/courses/100003/tabs", "/api/v1/courses/100004/tabs",
    ])
}

@Test func laterPassReturnsExactlyTheRecordingThatAppeared() async throws {
    let session = FakeSession(pages: try fixturePages())
    let store = FakeStore(courses: [courseRow(sitekey: "", followed: true)])
    let discovery = makeDiscovery(session: session, store: store)
    _ = try await discovery.discover()
    await session.setPage(sitePath, try extendedSitePage())

    let found = try await discovery.discover()

    #expect(found.map(\.id) == [900])
    let saved = try await store.recordings(courseID: 100001)
    #expect(saved.count == 10)
}

@Test func requestsAreSequentialAndPaced() async throws {
    let session = FakeSession(pages: try fixturePages())
    let store = FakeStore(courses: [courseRow(sitekey: "", followed: true)])

    _ = try await makeDiscovery(session: session, store: store, spacing: .seconds(5), canvasSpacing: .seconds(1)).discover()

    let events = await session.events
    let maxInFlight = await session.maxInFlight
    #expect(maxInFlight == 1)
    #expect(events.first.map(isRequest) == true)
    #expect(!zip(events, events.dropFirst()).contains { isRequest($0) && isRequest($1) })
    // Each request after the first waits: the full spacing before anything that reaches Leccap, the short one before a Canvas API call.
    for (pause, request) in zip(events.dropFirst(), events.dropFirst(2)) where !isRequest(pause) {
        guard case .request(let path) = request else { continue }
        #expect(pause == .pause(path.hasPrefix("/api/v1/") ? .seconds(1) : .seconds(5)), "before \(path)")
    }
}

@Test func savedCoursesSkipTheirTabsRequest() async throws {
    let session = FakeSession(pages: try fixturePages())
    let store = FakeStore(courses: [courseRow(sitekey: fixtureSitekey, followed: false)])

    _ = try await makeDiscovery(session: session, store: store).discover()

    let paths = await session.requestedPaths
    #expect(!paths.contains("/api/v1/courses/100001/tabs"))
    #expect(!paths.contains(sitePath))
    #expect(paths.contains("/api/v1/courses/100002/tabs"))
}

@Test func statsURLIsNeverRequested() async throws {
    let session = FakeSession(pages: try fixturePages())
    let store = FakeStore(courses: [courseRow(sitekey: "", followed: true)])
    let discovery = makeDiscovery(session: session, store: store)

    _ = try await discovery.discover()
    _ = try await discovery.discover()

    let paths = await session.requestedPaths
    #expect(paths.contains(productPath))
    #expect(!paths.contains { $0.contains("leccap_api") })
}

@Test func expiredSessionStopsThePass() async throws {
    var pages = try fixturePages(toolCourses: [100001, 100002])
    pages[toolPath101] = FetchedResponse(body: try fixtureData("okta-redirect.html"), finalURL: nil)
    let session = FakeSession(pages: pages)
    let store = FakeStore(courses: [
        courseRow(sitekey: "", followed: true),
        courseRow(id: 100002, code: "TEST 202", sitekey: "othersitekey000", followed: true),
    ])

    await #expect(throws: LeccapDiscoveryError.sessionExpired) {
        try await makeDiscovery(session: session, store: store).discover()
    }

    let paths = await session.requestedPaths
    #expect(paths.last == toolPath101)
    #expect(!paths.contains(productPath))
    #expect(!paths.contains("/leccap/site/othersitekey000"))
    let course = try #require(await store.course(id: 100001))
    #expect(course.sitekey == "")
}

@Test func followChangeDuringThePassIsKept() async throws {
    let store = FakeStore(courses: [courseRow(sitekey: "", followed: true)])
    let session = FakeSession(pages: try fixturePages(), onRequest: { url in
        if requestPath(url) == productPath {
            await store.setFollowed(false, courseID: 100001)
        }
    })

    _ = try await makeDiscovery(session: session, store: store).discover()

    let course = try #require(await store.course(id: 100001))
    #expect(course.isFollowed == false)
    #expect(course.sitekey == fixtureSitekey)
}

@Test func refreshKeepsTheAppsOwnFields() async throws {
    let kept = Recording(
        id: 1, playerKey: "K00001", courseID: 100001, rawTitle: "Old title",
        start: Date(timeIntervalSince1970: 1_788_294_541), duration: 3600, kind: .lecture,
        isHidden: true, renameOverride: "Renamed", transcriptState: .final
    )
    let session = FakeSession(pages: try fixturePages())
    let store = FakeStore(
        courses: [courseRow(sitekey: fixtureSitekey, followed: true)],
        recordings: [kept]
    )

    _ = try await makeDiscovery(session: session, store: store).discover()

    let row = try #require(await store.savedRecording(id: 1))
    #expect(row.rawTitle == "01 Intro, Exampleson")
    #expect(row.topic == "Intro")
    #expect(row.duration == 3600)
    #expect(row.isHidden)
    #expect(row.transcriptState == .final)
    #expect(row.renameOverride == "Renamed")
    let paths = await session.requestedPaths
    #expect(paths.contains(sitePath))
    #expect(!paths.contains(productPath))
}

@Test func failuresNameTheStepNotTheURL() async throws {
    let store = FakeStore(courses: [courseRow(sitekey: "", followed: true)])
    let discovery = LeccapDiscovery(fetcher: FailingSession(), store: store, pause: { _ in })

    do {
        _ = try await discovery.discover()
        Issue.record("The pass should have failed")
    } catch {
        #expect(error as? LeccapDiscoveryError == .requestFailed)
        #expect(!"\(error)".contains("https"))
        #expect(!"\(error)".contains("SECRET"))
    }
}

@Test func unreadableSitePageNamesTheStep() async throws {
    var pages = try fixturePages()
    pages[sitePath] = FetchedResponse(body: Data("<html>not a course site</html>".utf8), finalURL: nil)
    let session = FakeSession(pages: pages)
    let store = FakeStore(courses: [courseRow(sitekey: fixtureSitekey, followed: true)])

    await #expect(throws: LeccapDiscoveryError.unexpectedResponse(step: "site page")) {
        try await makeDiscovery(session: session, store: store).discover()
    }
}

@Test func unfollowedCourseWithTheToolIsSavedWithoutLeccapRequests() async throws {
    let session = FakeSession(pages: try fixturePages(toolCourses: [100001, 100002]))
    let store = FakeStore()

    let found = try await makeDiscovery(session: session, store: store).discover()

    #expect(found.isEmpty)
    let paths = await session.requestedPaths
    #expect(!paths.contains { $0.hasPrefix("/leccap") })
    let course = try #require(await store.course(id: 100002))
    #expect(course.code == "TEST 202")
    #expect(course.slug == "test202")
    #expect(course.isFollowed == false)
    #expect(course.sitekey == "")
    let skipped = try await store.course(id: 100003)
    #expect(skipped == nil)
}

/// The fixture site page with one more lecture, id 900, added at the top of its list.
private func extendedSitePage() throws -> FetchedResponse {
    let extra = #"{"id":900,"title":"02 Extra, Exampleson","timestamp":1788899341,"fileUnder":"Lecture - 002","description":"","captions":true,"url":"\/leccap\/player\/r\/K00900","topics":[]},"#
    let html = try fixtureText("site-page-101.html").replacingOccurrences(
        of: "var recordings = [", with: "var recordings = [" + extra
    )
    return FetchedResponse(body: Data(html.utf8), finalURL: nil)
}
