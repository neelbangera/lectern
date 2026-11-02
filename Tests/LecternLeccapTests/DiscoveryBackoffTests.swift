import Foundation
import LecternCore
import Testing
@testable import LecternLeccap

/// The pauses in a session's log, in order.
private func pauses(_ events: [FakeSession.Event]) -> [Duration] {
    events.compactMap { event in
        if case .pause(let duration) = event { return duration }
        return nil
    }
}

/// A scripted response with an HTTP status and a body.
private func httpResponse(_ code: Int, body: String = "") -> FetchedResponse {
    FetchedResponse(body: Data(body.utf8), finalURL: nil, statusCode: code)
}

@Test func rateLimitedRequestIsRetriedAndSucceeds() async throws {
    let session = try FakeSession(
        pages: fixturePages(),
        scripted: ["/api/v1/courses": [httpResponse(429)]]
    )
    let store = FakeStore()

    _ = try await makeDiscovery(session: session, store: store).discover()

    // The retry waits the first backoff step (the default spacing, 2 s) through the injected pause, then sends the same request again.
    let events = await session.events
    #expect(Array(events.prefix(3)) == [.request("/api/v1/courses"), .pause(.seconds(2)), .request("/api/v1/courses")])
    let courseListRequests = await session.requestedPaths.filter { $0 == "/api/v1/courses" }.count
    #expect(courseListRequests == 2)
    let saved = try await store.course(id: 100001)
    #expect(saved?.code == "TEST 101")
}

@Test func serviceUnavailableStopsAfterTheRetryLimit() async throws {
    // More responses than the pass can use, so one extra retry would show up in the count.
    let session = try FakeSession(
        pages: fixturePages(),
        scripted: ["/api/v1/courses": Array(repeating: httpResponse(503), count: backoffRetryLimit + 2)]
    )

    await #expect(throws: LeccapDiscoveryError.requestFailed) {
        try await makeDiscovery(session: session, store: FakeStore()).discover()
    }

    let events = await session.events
    #expect(events.filter { $0 == .request("/api/v1/courses") }.count == backoffRetryLimit + 1)
    // Each retry waits twice as long as the one before: 2 s, 4 s, then 8 s.
    #expect(pauses(events) == [.seconds(2), .seconds(4), .seconds(8)])
}

@Test func notFoundIsNotRetried() async throws {
    let session = try FakeSession(
        pages: fixturePages(),
        scripted: ["/api/v1/courses": [httpResponse(404, body: "<html>not found</html>")]]
    )

    await #expect(throws: LeccapDiscoveryError.requestFailed) {
        try await makeDiscovery(session: session, store: FakeStore()).discover()
    }

    #expect(await session.events == [.request("/api/v1/courses")])
}

@Test(arguments: [200, 429, 503])
func sessionExpiryIsNotRetried(statusCode: Int) async throws {
    let session = try FakeSession(
        pages: fixturePages(),
        scripted: ["/api/v1/courses": [
            FetchedResponse(body: fixtureData("okta-redirect.html"), finalURL: nil, statusCode: statusCode),
        ]]
    )

    await #expect(throws: LeccapDiscoveryError.sessionExpired) {
        try await makeDiscovery(session: session, store: FakeStore()).discover()
    }

    #expect(await session.events == [.request("/api/v1/courses")])
}
