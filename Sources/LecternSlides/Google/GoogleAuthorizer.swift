import Foundation

/// Sends Google requests. Failures to get an answer throw `GoogleError.network`; tests use a fake.
public protocol GoogleTransport: Sendable {
    /// Sends `request` and returns the body and HTTP status.
    func data(for request: URLRequest) async throws -> (Data, Int)
    /// Sends `request`, saves the body to a temporary file the caller owns, and returns it with the HTTP status.
    func download(for request: URLRequest) async throws -> (URL, Int)
}

/// Keeps the tokens between launches.
public protocol GoogleTokenStore: Sendable {
    /// The saved tokens, or nil when there are none.
    func load() -> GoogleTokens?
    /// Replaces the saved tokens.
    func save(_ tokens: GoogleTokens)
    /// Deletes the saved tokens.
    func delete()
}

/// Shows Google's sign-in page and returns the redirect it ends on.
public protocol GoogleWebSignIn: Sendable {
    /// Opens `url` and waits for a redirect to `callbackScheme`. Throws `GoogleError.cancelled` when the owner closes it.
    @MainActor func authorize(url: URL, callbackScheme: String) async throws -> URL
}

/// Holds the sign-in: runs it, refreshes the access token, and reports when Google stops accepting it.
public actor GoogleAuthorizer {
    /// A token this close to its expiry counts as expired, so it can't lapse in flight.
    private static let expiryMargin: TimeInterval = 60

    private var client: GoogleOAuthClient?
    private let store: any GoogleTokenStore
    private let transport: any GoogleTransport
    private let web: any GoogleWebSignIn
    private let now: @Sendable () -> Date
    private var tokens: GoogleTokens?
    private var refresh: Task<GoogleTokens, Error>?

    /// Creates the authorizer and loads any saved sign-in. A nil `client` makes sign-in throw `notConfigured`.
    public init(
        client: GoogleOAuthClient?,
        store: any GoogleTokenStore,
        transport: any GoogleTransport,
        web: any GoogleWebSignIn,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.client = client
        self.store = store
        self.transport = transport
        self.web = web
        self.now = now
        tokens = store.load()
    }

    /// Replaces the OAuth client at runtime (for example after the user enters a client ID in Settings).
    public func setClient(_ client: GoogleOAuthClient?) {
        self.client = client
    }

    /// Runs the whole sign-in and saves the tokens.
    public func signIn() async throws {
        guard let client else { throw GoogleError.notConfigured }
        let pkce = PKCEPair.random()
        let state = randomURLSafeString()
        let callback = try await web.authorize(
            url: client.authorizationURL(challenge: pkce.challenge, state: state),
            callbackScheme: client.redirectScheme
        )
        let code = try authorizationCode(fromCallback: callback, state: state)
        let (body, status) = try await transport.data(for: client.codeRequest(code: code, verifier: pkce.verifier))
        guard status == 200 else { throw GoogleError.signInFailed(failureCode(in: body)) }
        let response = try decodeTokenResponse(body)
        guard let refreshToken = response.refreshToken else { throw GoogleError.signInFailed("no_refresh_token") }
        guard response.scope?.split(separator: " ").contains(Substring(googleDriveScope)) == true else {
            throw GoogleError.readOnlyAccessNotGranted
        }
        keep(GoogleTokens(
            accessToken: response.accessToken,
            accessTokenExpiry: now().addingTimeInterval(response.expiresIn),
            refreshToken: refreshToken,
            signedInAt: now(),
            refreshTokenLifetime: response.refreshTokenExpiresIn
        ))
    }

    /// Forgets the sign-in on this Mac.
    public func signOut() {
        tokens = nil
        store.delete()
    }

    /// The saved sign-in's date and stated refresh lifetime, for the 7-day check.
    public var signInRecord: (signedInAt: Date, refreshTokenLifetime: TimeInterval?)? {
        tokens.map { ($0.signedInAt, $0.refreshTokenLifetime) }
    }

    /// A working access token, refreshing if needed. Pass a token Drive just refused as `rejected` to get a different one.
    public func accessToken(replacing rejected: String? = nil) async throws -> String {
        guard let tokens else { throw GoogleError.signInNeeded }
        if tokens.accessToken != rejected, tokens.accessTokenExpiry.timeIntervalSince(now()) > Self.expiryMargin {
            return tokens.accessToken
        }
        return try await refreshed(tokens).accessToken
    }

    /// Joins the refresh already running, or starts one, so parallel downloads share a single refresh.
    private func refreshed(_ current: GoogleTokens) async throws -> GoogleTokens {
        if let refresh {
            return try await refresh.value
        }
        let task = Task { try await performRefresh(current) }
        refresh = task
        defer { refresh = nil }
        return try await task.value
    }

    /// A failure never deletes the tokens: only the owner signs out, and a new sign-in replaces them. `invalid_grant` asks for that sign-in, and the next call tries the saved token again.
    private func performRefresh(_ current: GoogleTokens) async throws -> GoogleTokens {
        guard let client else { throw GoogleError.notConfigured }
        let (body, status) = try await transport.data(for: client.refreshRequest(refreshToken: current.refreshToken))
        // The owner may have signed out or in again during the request.
        guard tokens?.refreshToken == current.refreshToken else { throw GoogleError.signInNeeded }
        guard status == 200 else {
            let code = failureCode(in: body)
            if code == "invalid_grant" {
                throw GoogleError.signInNeeded
            }
            throw status >= 500 ? GoogleError.http(status) : GoogleError.signInFailed(code)
        }
        let response = try decodeTokenResponse(body)
        var updated = current
        updated.accessToken = response.accessToken
        updated.accessTokenExpiry = now().addingTimeInterval(response.expiresIn)
        updated.refreshToken = response.refreshToken ?? current.refreshToken
        keep(updated)
        return updated
    }

    private func keep(_ fresh: GoogleTokens) {
        tokens = fresh
        store.save(fresh)
    }

    private func decodeTokenResponse(_ body: Data) throws -> GoogleTokenResponse {
        do {
            return try JSONDecoder().decode(GoogleTokenResponse.self, from: body)
        } catch {
            throw GoogleError.unreadableResponse
        }
    }

    private func failureCode(in body: Data) -> String {
        shortGoogleCode(try? JSONDecoder().decode(GoogleTokenFailure.self, from: body).error)
    }
}
