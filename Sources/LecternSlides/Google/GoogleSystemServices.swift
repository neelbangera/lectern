import AppKit
import AuthenticationServices
import Foundation

/// Keeps the Google tokens in a file only the owner can read. A file, not the Keychain: the app is signed without an Apple Team ID, so the Keychain asks again after every rebuild.
public struct GoogleTokenFile: GoogleTokenStore {
    /// The file holding the tokens.
    public let file: URL

    /// Uses `credentials/google-drive.json` in Lectern's Application Support folder.
    public init(
        file: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Lectern/credentials/google-drive.json")
    ) {
        self.file = file
    }

    public func load() -> GoogleTokens? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(GoogleTokens.self, from: data)
    }

    /// A failed save is dropped, and the next launch signs in again.
    public func save(_ tokens: GoogleTokens) {
        guard let data = try? JSONEncoder().encode(tokens) else { return }
        let manager = FileManager.default
        let folder = file.deletingLastPathComponent()
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        guard (try? data.write(to: file, options: .atomic)) != nil else { return }
        try? manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }

    public func delete() {
        try? FileManager.default.removeItem(at: file)
    }
}

/// Stores the user's Google OAuth client ID in Application Support, outside any git checkout, so prebuilt apps can enable Drive sign-in without rebuilding.
public struct GoogleClientConfigFile: Sendable {
    private struct Payload: Codable {
        let clientId: String
    }

    /// The JSON file holding `{"clientId": "..."}`.
    public let file: URL

    /// Uses `config/google-oauth.json` in Lectern's Application Support folder.
    public init(
        file: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Lectern/config/google-oauth.json")
    ) {
        self.file = file
    }

    /// The saved client ID, or nil if absent or invalid.
    public func loadClientID() -> String? {
        guard let data = try? Data(contentsOf: file),
              let payload = try? JSONDecoder().decode(Payload.self, from: data) else { return nil }
        let trimmed = payload.clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        return GoogleOAuthClient(clientID: trimmed)?.clientID
    }

    /// Saves a validated client ID with 0600 permissions, or deletes the file when `clientID` is nil.
    public func saveClientID(_ clientID: String?) throws {
        let manager = FileManager.default
        guard let clientID else {
            if manager.fileExists(atPath: file.path) {
                try manager.removeItem(at: file)
            }
            return
        }
        let trimmed = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let valid = GoogleOAuthClient(clientID: trimmed) else {
            throw GoogleError.notConfigured
        }
        let folder = file.deletingLastPathComponent()
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(Payload(clientId: valid.clientID))
        try data.write(to: file, options: .atomic)
        try? manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}

/// Sends Google requests through a `URLSession` that keeps no cookies or cache.
public struct URLSessionGoogleTransport: GoogleTransport {
    private let session: URLSession

    /// Creates the transport.
    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        session = URLSession(configuration: configuration)
    }

    public func data(for request: URLRequest) async throws -> (Data, Int) {
        do {
            let (data, response) = try await session.data(for: request)
            return (data, try status(of: response))
        } catch let error as GoogleError {
            throw error
        } catch {
            throw GoogleError.network
        }
    }

    public func download(for request: URLRequest) async throws -> (URL, Int) {
        do {
            let (file, response) = try await session.download(for: request)
            return (file, try status(of: response))
        } catch let error as GoogleError {
            throw error
        } catch {
            throw GoogleError.network
        }
    }

    private func status(of response: URLResponse) throws -> Int {
        guard let http = response as? HTTPURLResponse else { throw GoogleError.unreadableResponse }
        return http.statusCode
    }
}

/// Signs in through `ASWebAuthenticationSession`, which opens the default browser, so the owner's Brave sign-in carries over.
@MainActor
public final class WebAuthenticationSignIn: NSObject, GoogleWebSignIn, ASWebAuthenticationPresentationContextProviding {
    private var active: ASWebAuthenticationSession?
    private var pending: CheckedContinuation<URL, Error>?
    /// Counts sign-ins, so a late answer from a cancelled session can't end the next one.
    private var attempt = 0

    /// Creates the sign-in presenter.
    public override init() {
        super.init()
    }

    /// A second sign-in cancels the first, so neither is left waiting.
    public func authorize(url: URL, callbackScheme: String) async throws -> URL {
        active?.cancel()
        finish(.failure(GoogleError.cancelled))
        attempt += 1
        let thisAttempt = attempt
        NSApp.activate()
        return try await withCheckedThrowingContinuation { continuation in
            pending = continuation
            // Apple calls this off the main thread, so it must not inherit this method's isolation.
            let completion: @Sendable (URL?, (any Error)?) -> Void = { [weak self] callback, error in
                let answer = Self.answer(callback: callback, error: error)
                Task { @MainActor in
                    guard let self, thisAttempt == self.attempt else { return }
                    self.finish(answer.mapError { $0 as Error })
                }
            }
            let session = ASWebAuthenticationSession(url: url, callback: .customScheme(callbackScheme), completionHandler: completion)
            session.presentationContextProvider = self
            active = session
            if !session.start() {
                finish(.failure(GoogleError.signInFailed("web_session_failed")))
            }
        }
    }

    /// What a finished session means. A failure keeps only the system's error code.
    private nonisolated static func answer(callback: URL?, error: (any Error)?) -> Result<URL, GoogleError> {
        if let callback { return .success(callback) }
        let failure = error as NSError?
        if failure?.domain == ASWebAuthenticationSessionErrorDomain, failure?.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
            return .failure(.cancelled)
        }
        return .failure(.signInFailed("web_session_\(failure?.code ?? 0)"))
    }

    /// Ends the waiting sign-in, if there is one.
    private func finish(_ result: Result<URL, Error>) {
        active = nil
        pending?.resume(with: result)
        pending = nil
    }

    public func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        NSApp.keyWindow ?? NSApp.windows.first ?? ASPresentationAnchor()
    }
}
