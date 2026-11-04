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

/// A throttled response with a `Retry-After` header, as the fake session sends it.
private func throttled(_ statusCode: Int, retryAfter: String) -> FetchedResponse {
    FetchedResponse(body: Data(), finalURL: nil, statusCode: statusCode, headers: ["Retry-After": retryAfter])
}

@Test(arguments: [429, 503])
func retryAfterSecondsReplacesTheComputedWait(statusCode: Int) async throws {
    let session = try FakeSession(
        pages: fixturePages(),
        scripted: ["/api/v1/courses": [throttled(statusCode, retryAfter: "3")]]
    )

    _ = try await makeDiscovery(session: session, store: FakeStore()).discover()

    // The header's 3 s replaces the 2 s first backoff step, and the retry then sends the same request.
    let events = await session.events
    #expect(Array(events.prefix(3)) == [.request("/api/v1/courses"), .pause(.seconds(3)), .request("/api/v1/courses")])
}

@Test func retryAfterHTTPDateReplacesTheComputedWait() async throws {
    let session = try FakeSession(
        pages: fixturePages(),
        scripted: ["/api/v1/courses": [throttled(429, retryAfter: "Thu, 01 Jan 1970 00:00:05 GMT")]]
    )

    // The clock is the epoch, so that date is 5 s away.
    _ = try await makeDiscovery(session: session, store: FakeStore(), now: { Date(timeIntervalSince1970: 0) }).discover()

    let events = await session.events
    #expect(Array(events.prefix(3)) == [.request("/api/v1/courses"), .pause(.seconds(5)), .request("/api/v1/courses")])
}

@Test func missingRetryAfterUsesTheComputedWait() async throws {
    let session = try FakeSession(
        pages: fixturePages(),
        scripted: ["/api/v1/courses": [httpResponse(429)]]
    )

    _ = try await makeDiscovery(session: session, store: FakeStore()).discover()

    let events = await session.events
    #expect(Array(events.prefix(3)) == [.request("/api/v1/courses"), .pause(.seconds(2)), .request("/api/v1/courses")])
}

@Test(arguments: ["600", "Thu, 01 Jan 1970 00:10:00 GMT"])
func retryAfterOverTheCapWaitsTheLongestBackoff(retryAfter: String) async throws {
    let session = try FakeSession(
        pages: fixturePages(),
        scripted: ["/api/v1/courses": [throttled(429, retryAfter: retryAfter)]]
    )

    // Both forms ask for 600 s from the epoch clock, so both are capped at 8 s, the last retry's backoff.
    _ = try await makeDiscovery(session: session, store: FakeStore(), now: { Date(timeIntervalSince1970: 0) }).discover()

    let events = await session.events
    #expect(Array(events.prefix(3)) == [.request("/api/v1/courses"), .pause(.seconds(8)), .request("/api/v1/courses")])
}

@Test func fetchedRetryAfterHeaderReplacesTheComputedWait() async throws {
    // The JSON `LeccapWebFetcher` decodes from the WebView, where `Headers.forEach` lowercases the header name.
    let json = #"{"status":429,"url":"https://canvas.example.invalid/api/v1/courses","headers":{"retry-after":"3"},"body":""}"#
    let response = try #require(decodeFetchResult(json))
    let session = try FakeSession(
        pages: fixturePages(),
        scripted: ["/api/v1/courses": [response]]
    )

    _ = try await makeDiscovery(session: session, store: FakeStore()).discover()

    let events = await session.events
    #expect(Array(events.prefix(3)) == [.request("/api/v1/courses"), .pause(.seconds(3)), .request("/api/v1/courses")])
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
