import Foundation
import LecternCore
@testable import LecternLeccap

/// The sitekey in `product.json` and the fixture site path it leads to.
let fixtureSitekey = "testsitekey0000000"
let sitePath = "/leccap/site/testsitekey0000000"
let productPath = "/leccap/player/api/product/"
let toolPath101 = "/courses/100001/external_tools/1262"

/// The path of a request URL. `URL.path` drops the trailing slash of `/leccap/player/api/product/`, so this keeps it.
func requestPath(_ url: URL) -> String {
    url.path(percentEncoded: false)
}

/// The key a request's page is stored under: `path?page=N` when the request has a `page` query item, otherwise the path.
func pageKey(_ url: URL) -> String {
    let page = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
        .first { $0.name == "page" }?.value
    guard let page else {
        return requestPath(url)
    }
    return "\(requestPath(url))?page=\(page)"
}

/// Pages for a pass over the fixture courses, keyed by URL path. `toolCourses` are the courses whose tabs list the recordings tool.
func fixturePages(toolCourses: Set<Int> = [100001]) throws -> [String: FetchedResponse] {
    var pages: [String: FetchedResponse] = [
        "/api/v1/courses": FetchedResponse(body: try fixtureData("canvas-courses.json"), finalURL: nil),
        toolPath101: FetchedResponse(body: try fixtureData("site-page-101.html"), finalURL: nil),
        sitePath: FetchedResponse(body: try fixtureData("site-page-101.html"), finalURL: nil),
        productPath: FetchedResponse(body: try fixtureData("product.json"), finalURL: nil),
    ]
    for id in [100001, 100002, 100003, 100004] {
        let tabs = toolCourses.contains(id) ? "canvas-tabs-with-recordings.json" : "canvas-tabs-without-recordings.json"
        pages["/api/v1/courses/\(id)/tabs"] = FetchedResponse(body: try fixtureData(tabs), finalURL: nil)
    }
    return pages
}

/// A fake Canvas and Leccap session. It answers from pages keyed by URL path, and logs every request and pause in order.
///
/// `scripted` responses for a path are used first, one per request in order, before the pages answer. That lets a test send a 429 once and then the normal page.
actor FakeSession: LeccapSessionFetcher {
    /// One step of a pass: a request for a path, or a pause before the next one.
    enum Event: Equatable {
        case request(String)
        case pause(Duration)
    }

    private var pages: [String: FetchedResponse]
    private var scripted: [String: [FetchedResponse]]
    private var inFlight = 0
    private(set) var events: [Event] = []
    private(set) var maxInFlight = 0
    private let onRequest: (@Sendable (URL) async -> Void)?

    init(
        pages: [String: FetchedResponse],
        scripted: [String: [FetchedResponse]] = [:],
        onRequest: (@Sendable (URL) async -> Void)? = nil
    ) {
        self.pages = pages
        self.scripted = scripted
        self.onRequest = onRequest
    }

    /// The request paths, in order.
    var requestedPaths: [String] {
        events.compactMap { event in
            if case .request(let path) = event { return path }
            return nil
        }
    }

    func fetch(_ url: URL) async throws -> FetchedResponse {
        events.append(.request(requestPath(url)))
        inFlight += 1
        maxInFlight = max(maxInFlight, inFlight)
        defer { inFlight -= 1 }
        // Give any overlapping request a chance to start before this one ends.
        await Task.yield()
        await onRequest?(url)
        if var queue = scripted[requestPath(url)], !queue.isEmpty {
            let next = queue.removeFirst()
            scripted[requestPath(url)] = queue
            return next
        }
        // A page-keyed entry wins; otherwise the path entry answers every page of that path.
        guard let page = pages[pageKey(url)] ?? pages[requestPath(url)] else {
            throw FakeSessionError.noPage
        }
        return page
    }

    func recordPause(_ duration: Duration) {
        events.append(.pause(duration))
    }

    func setPage(_ path: String, _ page: FetchedResponse) {
        pages[path] = page
    }
}

/// Raised by the fake when a test asks for a path it has no page for.
enum FakeSessionError: Error {
    case noPage
}

/// A session that fails every request with an error whose text carries a URL and a token.
struct FailingSession: LeccapSessionFetcher {
    struct TransportFailure: Error, CustomStringConvertible {
        var description: String { "https://umich.instructure.com/api/v1/courses?token=SECRET-TOKEN" }
    }

    func fetch(_ url: URL) async throws -> FetchedResponse {
        throw TransportFailure()
    }
}

/// An in-memory store with the same overwrite rules as the app's upserts: each call replaces the fields it writes.
actor FakeStore: DiscoveryStore {
    private var courseRows: [Int: Course]
    private var recordingRows: [Int: Recording]

    init(courses: [Course] = [], recordings: [Recording] = []) {
        courseRows = Dictionary(uniqueKeysWithValues: courses.map { ($0.id, $0) })
        recordingRows = Dictionary(uniqueKeysWithValues: recordings.map { ($0.id, $0) })
    }

    func course(id: Int) async throws -> Course? {
        courseRows[id]
    }

    func recordings(courseID: Int) async throws -> [Recording] {
        recordingRows.values.filter { $0.courseID == courseID }.sorted { $0.start < $1.start }
    }

    func upsertCourse(_ course: Course) async throws {
        courseRows[course.id] = course
    }

    func upsertRecordings(_ recordings: [Recording]) async throws {
        for recording in recordings {
            recordingRows[recording.id] = recording
        }
    }

    /// Changes the owner's follow flag, as the app does outside a pass.
    func setFollowed(_ isFollowed: Bool, courseID: Int) {
        courseRows[courseID]?.isFollowed = isFollowed
    }

    /// A saved recording by id, for checks after a pass.
    func savedRecording(id: Int) -> Recording? {
        recordingRows[id]
    }
}

/// A course row as the app would hold it before a pass. Canvas fields are set as for the fixture course.
func courseRow(id: Int = 100001, code: String = "TEST 101", sitekey: String, followed: Bool) -> Course {
    Course(
        id: id,
        code: code,
        slug: code.lowercased().filter { $0.isLetter || $0.isNumber },
        term: "Fall 2026",
        termSlug: "fall-2026",
        sitekey: sitekey,
        isFollowed: followed
    )
}

/// A discovery pass over a fake session and store, with the pauses recorded in the session.
func makeDiscovery(
    session: FakeSession,
    store: FakeStore,
    spacing: Duration = .seconds(2),
    canvasSpacing: Duration = .milliseconds(250),
    now: @escaping @Sendable () -> Date = { Date() }
) -> LeccapDiscovery {
    LeccapDiscovery(
        fetcher: session,
        store: store,
        spacing: spacing,
        canvasSpacing: canvasSpacing,
        pause: { duration in await session.recordPause(duration) },
        now: now
    )
}

/// Whether an event is a request, as opposed to a pause.
func isRequest(_ event: FakeSession.Event) -> Bool {
    if case .request = event { return true }
    return false
}
