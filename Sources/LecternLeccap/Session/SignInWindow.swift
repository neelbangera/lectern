import AppKit
import WebKit

/// The visible sign-in window. It opens Canvas, and the owner goes through UMich Okta and Duo there. It finishes when `isSignedIn` first says yes after a Canvas page loads.
@MainActor
final class SignInWindow: NSObject {
    private let window: NSWindow
    private let webView: WKWebView
    private let isSignedIn: @MainActor () async -> Bool
    private var continuation: CheckedContinuation<Void, Error>?

    /// Creates the window on the session in `configuration`.
    init(configuration: WKWebViewConfiguration, isSignedIn: @escaping @MainActor () async -> Bool) {
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 520, height: 720), configuration: configuration)
        window = NSWindow(
            contentRect: webView.frame,
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        self.isSignedIn = isSignedIn
        super.init()
        window.title = "Sign in to UMich"
        window.contentView = webView
        window.isReleasedWhenClosed = false
        window.delegate = self
        webView.navigationDelegate = self
        webView.uiDelegate = self
    }

    /// Shows the window and waits for sign-in. Throws when the owner closes it.
    func run() async throws {
        webView.load(URLRequest(url: canvasSignInURL))
        window.center()
        bringForward()
        try await withCheckedThrowingContinuation { continuation = $0 }
    }

    /// Brings the window to the front.
    func bringForward() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// Ends `run` once. Closing the window afterwards reports nothing more.
    private func finish(_ result: Result<Void, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(with: result)
        window.close()
    }
}

extension SignInWindow: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView.url?.host == canvasDomain else { return }
        Task {
            if await isSignedIn() {
                finish(.success(()))
            }
        }
    }
}

extension SignInWindow: WKUIDelegate {
    /// Opens a page that asks for a new window in this one, because a sign-in step can do that.
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        webView.load(navigationAction.request)
        return nil
    }
}

extension SignInWindow: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        finish(.failure(UMichSignInError.cancelled))
    }
}
