import Foundation
import OSLog
import WebKit

private let logger = Logger(subsystem: "com.neelbangera.lectern", category: "umich-session")

/// Canvas's host.
let canvasDomain = "umich.instructure.com"
/// Leccap's host.
let leccapDomain = "leccap.engin.umich.edu"
/// The Canvas page the sign-in window opens.
let canvasHomeURL = URL(string: "https://\(canvasDomain)/")!
/// The Canvas call that answers 200 only with a live session.
let canvasSelfURL = URL(string: "https://\(canvasDomain)/api/v1/users/self")!

/// Names Lectern's website data on disk. It stays fixed, or the saved session is lost.
private let dataStoreID = UUID(uuidString: "6E2B8C14-3D57-4A0E-9F21-7C1D5A9B4E30")!
/// UserDefaults key for whether a sign-in has succeeded and hasn't been ended.
private let signedInKey = "umichSignedIn"
/// Added to WebKit's user agent, because some sign-in pages refuse a browser that doesn't name Safari.
private let userAgentSuffix = "Version/18.0 Safari/605.1.15"

/// Why a UMich sign-in didn't finish.
public enum UMichSignInError: LocalizedError, Sendable {
    /// The owner closed the sign-in window.
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .cancelled: "UMich sign-in was cancelled."
        }
    }
}

/// The owner's UMich session, kept in a persistent WebKit data store that the sign-in window and the hidden worker share, with its session-only cookies copied to a private file. The password never passes through Lectern.
@MainActor
public final class UMichWebSession: NSObject {
    /// Whether a session is held, as of the last sign-in or sign-out. A session can end later without this changing; `fetcher` reports that as expiry.
    public private(set) var isSignedIn: Bool
    /// Loads Canvas and Leccap pages with this session.
    public let fetcher: LeccapWebFetcher

    private let dataStore: WKWebsiteDataStore
    private let defaults: UserDefaults
    private let vault = SessionCookieVault()
    /// The pending cookie save, which a newer change replaces.
    private var pendingSave: Task<Void, Never>?
    /// The open sign-in window.
    private var window: SignInWindow?
    /// The sign-in in progress, which a second caller joins.
    private var signingIn: Task<Void, Error>?

    /// Opens the saved session. `defaults` keeps the signed-in flag.
    public init(defaults: UserDefaults = .standard) {
        let dataStore = WKWebsiteDataStore(forIdentifier: dataStoreID)
        let saved = defaults.bool(forKey: signedInKey) ? vault.load() : []
        self.dataStore = dataStore
        self.defaults = defaults
        isSignedIn = !saved.isEmpty
        fetcher = LeccapWebFetcher(configuration: Self.configuration(dataStore: dataStore))
        super.init()
        fetcher.waitBeforeFirstRequest(for: Task {
            for cookie in saved {
                await dataStore.httpCookieStore.setCookie(cookie)
            }
        })
        dataStore.httpCookieStore.add(self)
    }

    /// Signs in, showing the sign-in window only when Canvas doesn't accept the saved session and no browser on this Mac has a UMich sign-in to borrow. Throws when the owner closes the window.
    public func signIn() async throws {
        if let signingIn {
            window?.bringForward()
            return try await signingIn.value
        }
        let task = Task {
            defer {
                self.signingIn = nil
                self.window = nil
            }
            if await !self.fetcher.hasCanvasSession(), await !self.signInFromBrowser() {
                let window = SignInWindow(configuration: Self.configuration(dataStore: self.dataStore)) { [fetcher] in
                    await fetcher.hasCanvasSession()
                }
                self.window = window
                try await window.run()
            }
            self.setSignedIn(true)
            await self.saveCookies()
        }
        signingIn = task
        try await task.value
    }

    /// Borrows a UMich sign-in from the owner's browsers, Brave first, so they sign in where their passwords, passkeys, and Touch ID work. Each candidate's cookies are tried in the hidden web view and removed again if Canvas doesn't accept them.
    private func signInFromBrowser() async -> Bool {
        let candidates = await Task.detached { findBrowserSignIns() }.value
        for candidate in candidates {
            // Off the main thread: reading a Chromium key can wait on the keychain's "allow" prompt.
            guard let cookies = try? await Task.detached(operation: { try candidate.cookies() }).value, !cookies.isEmpty else {
                Self.log("couldn't read the sign-in from \(candidate.source.name)")
                continue
            }
            for cookie in cookies {
                await dataStore.httpCookieStore.setCookie(cookie)
            }
            if await fetcher.signInThroughCanvas() {
                Self.log("signed in with the session from \(candidate.source.name)")
                return true
            }
            Self.log("\(candidate.source.name)'s session wasn't accepted")
            for cookie in cookies {
                await dataStore.httpCookieStore.deleteCookie(cookie)
            }
        }
        return false
    }

    /// Logs a sign-in step. Never pass cookies, URLs, or account names.
    private static func log(_ message: String) {
        logger.info("\(message, privacy: .public)")
    }

    /// Forgets the session by deleting all of Lectern's website data.
    public func signOut() {
        setSignedIn(false)
        pendingSave?.cancel()
        vault.delete()
        dataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {}
    }

    /// The session's cookies. Never log these.
    public func cookies() async -> [HTTPCookie] {
        await dataStore.httpCookieStore.allCookies()
    }

    /// Copies the session-only cookies to their file, while signed in.
    private func saveCookies() async {
        let cookies = await dataStore.httpCookieStore.allCookies().filter(\.isSessionOnly)
        if isSignedIn {
            vault.save(cookies)
        }
    }

    /// Records whether a session is held.
    private func setSignedIn(_ signedIn: Bool) {
        isSignedIn = signedIn
        defaults.set(signedIn, forKey: signedInKey)
    }

    /// A web view configuration on the shared data store. Each web view needs its own.
    private static func configuration(dataStore: WKWebsiteDataStore) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = dataStore
        configuration.applicationNameForUserAgent = userAgentSuffix
        return configuration
    }
}

extension UMichWebSession: WKHTTPCookieStoreObserver {
    /// Saves a second after the cookies stop changing, because Canvas changes them on many responses.
    public nonisolated func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
        Task { @MainActor in
            guard isSignedIn else { return }
            pendingSave?.cancel()
            pendingSave = Task {
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled {
                    await saveCookies()
                }
            }
        }
    }
}
