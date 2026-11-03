import Foundation

/// Loads pages with the owner's signed-in session. `LeccapWebFetcher` implements this on the hidden WebView.
///
/// Discovery calls it one request at a time. For the Canvas tool page, the body is the Leccap site page that the LTI launch returns.
public protocol LeccapSessionFetcher: Sendable {
    /// Loads `url` with GET and returns the body and the URL the request ended at, after redirects.
    func fetch(_ url: URL) async throws -> FetchedResponse
}

/// A fetched page: its body, the URL it ended at, and its HTTP status. An Okta final host or an Okta sign-in body means the session has expired.
public struct FetchedResponse: Sendable, Equatable {
    /// Response body, as received.
    public var body: Data
    /// URL after redirects, or nil when the fetcher doesn't know it.
    public var finalURL: URL?
    /// HTTP status. A fetcher that doesn't report one leaves the default 200, so no backoff ever runs.
    public var statusCode: Int

    /// Creates a response.
    public init(body: Data, finalURL: URL?, statusCode: Int = 200) {
        self.body = body
        self.finalURL = finalURL
        self.statusCode = statusCode
    }
}
