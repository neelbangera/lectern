import Foundation
@testable import LecternSlides

// Fakes for Google sign-in and the Drive API. Nothing here touches the network or the Keychain.

/// The tokens a fake sign-in starts with, valid for an hour from `now`.
func sampleTokens(now: Date, access: String = "old-access") -> GoogleTokens {
    GoogleTokens(accessToken: access, accessTokenExpiry: now.addingTimeInterval(3_600), refreshToken: "old-refresh", signedInAt: now)
}

/// A token store in memory.
final class FakeTokenStore: GoogleTokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var saved: GoogleTokens?

    init(_ tokens: GoogleTokens? = nil) {
        saved = tokens
    }

    func load() -> GoogleTokens? {
        lock.withLock { saved }
    }

    func save(_ tokens: GoogleTokens) {
        lock.withLock { saved = tokens }
    }

    func delete() {
        lock.withLock { saved = nil }
    }
}

/// A sign-in page that answers at once, by a rule the test supplies.
struct FakeWebSignIn: GoogleWebSignIn {
    /// Builds the redirect from the sign-in page's URL.
    var answer: @Sendable (URL) throws -> URL = { url in
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let state = items.first { $0.name == "state" }?.value ?? ""
        return URL(string: "com.googleusercontent.apps.test:/oauth2redirect?code=the-code&state=\(state)")!
    }

    @MainActor func authorize(url: URL, callbackScheme: String) async throws -> URL {
        try answer(url)
    }
}

/// A transport that answers from a test's rule, and records each request.
final class FakeGoogleTransport: GoogleTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [URLRequest] = []
    private let respond: @Sendable (URLRequest) async throws -> (Data, Int)

    init(respond: @escaping @Sendable (URLRequest) async throws -> (Data, Int)) {
        self.respond = respond
    }

    var requests: [URLRequest] {
        lock.withLock { recorded }
    }

    func data(for request: URLRequest) async throws -> (Data, Int) {
        lock.withLock { recorded.append(request) }
        return try await respond(request)
    }

    func download(for request: URLRequest) async throws -> (URL, Int) {
        let (body, status) = try await data(for: request)
        let file = FileManager.default.temporaryDirectory.appending(path: "fake-drive-\(UUID().uuidString)")
        try body.write(to: file)
        return (file, status)
    }
}

/// Counts down refused requests, for an answer that changes between calls.
final class Refusals: @unchecked Sendable {
    private let lock = NSLock()
    private var left: Int

    init(count: Int) {
        left = count
    }

    /// Whether this request is refused.
    func takeOne() -> Bool {
        lock.withLock {
            left -= 1
            return left >= 0
        }
    }
}

/// A fixed clock.
func fixedDate() -> Date {
    Date(timeIntervalSince1970: 1_790_000_000)
}

/// The test client.
func testClient() -> GoogleOAuthClient {
    GoogleOAuthClient(clientID: "test.apps.googleusercontent.com")!
}

/// A token endpoint success body.
func tokenBody(access: String = "new-access", refresh: String? = nil, scope: String = googleDriveScope) -> Data {
    var fields: [String: Any] = ["access_token": access, "expires_in": 3_600, "scope": scope]
    fields["refresh_token"] = refresh
    return try! JSONSerialization.data(withJSONObject: fields)
}

/// The form fields of a token request.
func formFields(_ request: URLRequest) -> [String: String] {
    let body = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
    var fields: [String: String] = [:]
    for pair in body.split(separator: "&") {
        let parts = pair.split(separator: "=", maxSplits: 1).map { String($0).removingPercentEncoding ?? "" }
        fields[parts[0]] = parts.count > 1 ? parts[1] : ""
    }
    return fields
}
