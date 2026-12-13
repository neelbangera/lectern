import Foundation
import OSLog
import WebKit

/// Longest one page load may take, redirects included.
private let navigationTimeout: Duration = .seconds(30)
/// How long a finished page must stay put before it counts as the end of its redirects. Okta and the LTI launch redirect from scripts, after the first page finishes.
private let navigationSettle: Duration = .seconds(3)
/// How often a page load is checked.
private let navigationPoll: Duration = .milliseconds(100)

/// Runs `fetch` for one URL and returns JSON for `FetchResult`, or null when the request failed. A redirect to Okta fails here, because Okta sends no CORS headers.
private let fetchScript = """
    try {
        const response = await fetch(url, { credentials: "include", signal: AbortSignal.timeout(30000) });
        const headers = {};
        response.headers.forEach((value, name) => { headers[name] = value; });
        return JSON.stringify({ status: response.status, url: response.url, headers, body: await response.text() });
    } catch {
        return null;
    }
    """

/// Reads the HTML of the page the web view is showing.
private let documentScript = "return document.documentElement.outerHTML;"

/// Loads pages in a hidden `WKWebView` with the owner's session, so Leccap requests come from a real browser engine.
///
/// Requests run one at a time. A normal URL runs `fetch` inside a page on that URL's origin. The Canvas tool page is opened instead, because Canvas signs the LTI launch in the page.
@MainActor
public final class LeccapWebFetcher: NSObject, LeccapSessionFetcher {
    private static let logger = Logger(subsystem: "com.neelbangera.lectern", category: "umich-session")
    private let webView: WKWebView
    /// Ends when the latest request has ended.
    private var lastRequest: Task<Void, Never>?
    /// Page loads finished since the current navigation started.
    private var finishedLoads = 0
    /// Whether the current navigation has failed.
    private var loadFailed = false
    /// HTTP status of the latest main-frame response.
    private var pageStatus = 200
    /// Whether the web view shows an empty local page rather than a real one, whose scripts could keep running between requests.
    private var onEmptyPage = false

    /// Creates a fetcher that uses the session in `configuration`.
    init(configuration: WKWebViewConfiguration) {
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
    }

    /// Holds the first request until `task` ends. The session uses this to restore its cookies.
    func waitBeforeFirstRequest(for task: Task<Void, Never>) {
        lastRequest = task
    }

    public func fetch(_ url: URL) async throws -> FetchedResponse {
        let previous = lastRequest
        let request = Task {
            await previous?.value
            try Task.checkCancellation()
            return try await self.perform(url)
        }
        lastRequest = Task { _ = await request.result }
        return try await withTaskCancellationHandler {
            try await request.value
        } onCancel: {
            request.cancel()
        }
    }

    /// Whether Canvas accepts the session right now.
    func hasCanvasSession() async -> Bool {
        do {
            return try await fetch(canvasSelfURL).statusCode == 200
        } catch {
            return false
        }
    }

    /// Opens Canvas in the hidden web view and lets it sign in through Okta, which needs no page when Okta's own session is alive. Returns whether Canvas accepts the session afterwards.
    func signInThroughCanvas() async -> Bool {
        let previous = lastRequest
        let request = Task { () -> Bool in
            await previous?.value
            let renewed = await self.renewCanvasSession()
            await self.park()
            return renewed
        }
        lastRequest = Task { _ = await request.value }
        return await request.value
    }

    /// Runs one request, then parks the web view on an empty page.
    private func perform(_ url: URL) async throws -> FetchedResponse {
        do {
            let response = try await send(url)
            await park()
            return response
        } catch {
            await park()
            throw error
        }
    }

    /// Runs one request and leaves the web view wherever it ended. A Canvas API 401 is the expiry signal there, because Canvas never redirects its API to Okta. Canvas's own session ends long before Okta's, so a 401 first renews Canvas through Okta and tries once more.
    private func send(_ url: URL) async throws -> FetchedResponse {
        let response = try await isToolLaunch(url) ? launchTool(url) : scriptedFetch(url)
        guard isCanvasSignedOut(url: url, statusCode: response.statusCode) else { return response }
        guard await renewCanvasSession() else { throw LeccapDiscoveryError.sessionExpired }
        let retried = try await scriptedFetch(url)
        if isCanvasSignedOut(url: url, statusCode: retried.statusCode) {
            throw LeccapDiscoveryError.sessionExpired
        }
        return retried
    }

    /// Opens Canvas's home page so Canvas signs in again through Okta, and checks Canvas's API. Call only inside a queued request.
    private func renewCanvasSession() async -> Bool {
        _ = try? await navigate { self.webView.load(URLRequest(url: canvasSignInURL)) } arrived: {
            $0.host == canvasDomain && !$0.path.hasPrefix("/login")
        }
        let stoppedAt = Self.place(webView.url)
        let check = try? await scriptedFetch(canvasSelfURL)
        if check?.statusCode != 200 {
            Self.logger.notice("Canvas renewal stopped at \(stoppedAt, privacy: .public)")
        }
        return check?.statusCode == 200
    }

    /// Names the page a renewal stopped at, for the log: a known sign-in step, or just the host. Never logs a path or query.
    private static func place(_ url: URL?) -> String {
        switch url?.host {
        case canvasDomain?: "Canvas /\(url?.pathComponents.dropFirst().first ?? "")"
        case "okta.umich.edu"?: "Okta sign-in"
        case "weblogin.umich.edu"?, "shibboleth.umich.edu"?: "UMich weblogin"
        case let host? where host.hasSuffix("duosecurity.com"): "Duo"
        case nil: "no page"
        case let host?: host
        }
    }

    /// Fetches a URL from a page on its origin. If that fails, opens the URL as a page, which lets Okta redirect back when its own session is alive, and tries again. A page that stops at sign-in is returned, so expiry detection sees it.
    private func scriptedFetch(_ url: URL) async throws -> FetchedResponse {
        try await openOrigin(of: url)
        if let response = try await runFetch(url) {
            return response
        }
        let landed = try await navigate { self.webView.load(URLRequest(url: url)) } arrived: { $0.host == url.host }
        guard landed.host == url.host else {
            return FetchedResponse(body: Data(), finalURL: landed, statusCode: pageStatus)
        }
        guard let response = try await runFetch(url) else {
            throw LeccapDiscoveryError.requestFailed
        }
        return response
    }

    /// Opens a Canvas tool page full-window and returns the Leccap page the launch ends on.
    private func launchTool(_ url: URL) async throws -> FetchedResponse {
        let launch = fullWindowLaunchURL(url)
        let landed = try await navigate { self.webView.load(URLRequest(url: launch)) } arrived: { $0.host == leccapDomain }
        guard landed.host == leccapDomain else {
            return FetchedResponse(body: Data(), finalURL: landed, statusCode: pageStatus)
        }
        let html = try await webView.callAsyncJavaScript(documentScript, contentWorld: .defaultClient) as? String
        return FetchedResponse(body: Data((html ?? "").utf8), finalURL: landed, statusCode: pageStatus)
    }

    /// Puts the web view on an empty local page with the URL's origin, unless it is on that origin already. No request is sent.
    private func openOrigin(of url: URL) async throws {
        guard let origin = originURL(of: url) else { throw LeccapDiscoveryError.requestFailed }
        guard originURL(of: webView.url) != origin else { return }
        try await showEmptyPage(origin)
    }

    /// Swaps a real page for an empty one on the same origin, so no Canvas or Leccap script runs while the fetcher waits for its next request. Runs inside a queued request, or right after one.
    private func park() async {
        guard !onEmptyPage, let origin = originURL(of: webView.url) else { return }
        try? await showEmptyPage(origin)
    }

    /// Loads an empty local page with `origin` as its URL. No request is sent.
    private func showEmptyPage(_ origin: URL) async throws {
        _ = try await navigate {
            self.webView.loadSimulatedRequest(URLRequest(url: origin), responseHTML: "<!doctype html>")
        } arrived: { _ in true }
        onEmptyPage = true
    }

    /// Runs `fetch` in the current page. Returns nil when the request failed.
    private func runFetch(_ url: URL) async throws -> FetchedResponse? {
        let json = try await webView.callAsyncJavaScript(
            fetchScript,
            arguments: ["url": url.absoluteString],
            contentWorld: .defaultClient
        ) as? String
        return json.flatMap(decodeFetchResult)
    }

    /// Starts a navigation and waits for it. Returns where it ended: the first finished page that `arrived` accepts, or a page that stayed put for `navigationSettle`.
    private func navigate(_ start: () -> Void, arrived: (URL) -> Bool) async throws -> URL {
        onEmptyPage = false
        finishedLoads = 0
        loadFailed = false
        start()
        let clock = ContinuousClock()
        let deadline = clock.now + navigationTimeout
        var quietSince: ContinuousClock.Instant?
        while clock.now < deadline {
            try await Task.sleep(for: navigationPoll)
            if webView.isLoading || finishedLoads == 0 {
                if loadFailed { throw LeccapDiscoveryError.requestFailed }
                quietSince = nil
                continue
            }
            guard let url = webView.url else { throw LeccapDiscoveryError.requestFailed }
            if arrived(url) { return url }
            let since = quietSince ?? clock.now
            quietSince = since
            if clock.now - since >= navigationSettle { return url }
        }
        throw LeccapDiscoveryError.requestFailed
    }
}

extension LeccapWebFetcher: WKNavigationDelegate {
    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        finishedLoads += 1
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        noteFailure(error)
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        noteFailure(error)
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse
    ) async -> WKNavigationResponsePolicy {
        if navigationResponse.isForMainFrame, let http = navigationResponse.response as? HTTPURLResponse {
            pageStatus = http.statusCode
        }
        return .allow
    }

    /// Records a failed load. A cancelled load is only a redirect replacing it.
    private func noteFailure(_ error: Error) {
        let error = error as NSError
        if !(error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled) {
            loadFailed = true
        }
    }
}

/// What `fetchScript` returns. `headers` is optional, so a result without it still decodes instead of failing the request.
private struct FetchResult: Decodable {
    let status: Int
    let url: String
    let headers: [String: String]?
    let body: String
}

/// Reads `fetchScript`'s JSON into a response, headers included, or returns nil when it can't be read.
func decodeFetchResult(_ json: String) -> FetchedResponse? {
    guard let result = try? JSONDecoder().decode(FetchResult.self, from: Data(json.utf8)) else { return nil }
    return FetchedResponse(
        body: Data(result.body.utf8),
        finalURL: URL(string: result.url),
        statusCode: result.status,
        headers: result.headers ?? [:]
    )
}

/// Whether a URL is a Canvas tool page, which only signs its LTI launch when opened as a page.
func isToolLaunch(_ url: URL) -> Bool {
    url.host == canvasDomain && url.path.wholeMatch(of: /\/courses\/\d+\/external_tools\/\d+/) != nil
}

/// The tool page with Canvas's own frame turned off, so the launch fills the window and Leccap's cookies are first-party.
func fullWindowLaunchURL(_ url: URL) -> URL {
    url.appending(queryItems: [URLQueryItem(name: "display", value: "borderless")])
}

/// Whether a response is the Canvas API refusing a signed-out session.
func isCanvasSignedOut(url: URL, statusCode: Int) -> Bool {
    url.host == canvasDomain && url.path.hasPrefix("/api/") && statusCode == 401
}

/// The scheme and host of a URL, as a URL, or nil when it has neither.
func originURL(of url: URL?) -> URL? {
    guard let url, let scheme = url.scheme, let host = url.host else { return nil }
    return URL(string: "\(scheme)://\(host)/")
}
