import CryptoKit
import Foundation
import Security

/// The only scope Lectern asks for. `docs/SETUP.md` says why it is this one.
let googleDriveScope = "https://www.googleapis.com/auth/drive.readonly"

/// Errors from Google sign-in and the Drive API. None of them carries a token, a URL, or a client ID, so job errors and banners can show them.
public enum GoogleError: LocalizedError, Equatable, Sendable {
    /// The built app has no client ID. `tools/build-app.sh` adds it from the ignored config.
    case notConfigured
    /// The owner closed the sign-in window.
    case cancelled
    /// The owner signed in but didn't allow read-only Drive access.
    case readOnlyAccessNotGranted
    /// No sign-in is held, or Google refused the saved one. The owner has to sign in again.
    case signInNeeded
    /// Google refused the sign-in, with its short error code.
    case signInFailed(String)
    /// Drive answered with this HTTP status.
    case http(Int)
    /// The request didn't get an answer.
    case network
    /// The answer wasn't what the API documents.
    case unreadableResponse

    public var errorDescription: String? {
        switch self {
        case .notConfigured: "Google Drive sign-in isn't configured yet. Add a Google OAuth client ID in Settings (see docs/SETUP.md)."
        case .cancelled: "Google sign-in was cancelled."
        case .readOnlyAccessNotGranted: "Google sign-in finished without read-only Drive access."
        case .signInNeeded: "Drive re-sign-in needed."
        case .signInFailed(let code): "Google refused the sign-in (\(code))."
        case .http(let status): "Google Drive answered with status \(status)."
        case .network: "Couldn't reach Google."
        case .unreadableResponse: "Google sent an answer Lectern can't read."
        }
    }
}

/// The OAuth client Lectern signs in with, which is Google's iOS type: PKCE, no client secret, and a custom scheme redirect.
public struct GoogleOAuthClient: Equatable, Sendable {
    private static let idSuffix = ".apps.googleusercontent.com"

    /// The client ID, ending in `.apps.googleusercontent.com`.
    public let clientID: String

    /// Creates a client, or nil when `clientID` doesn't have the shape of a Google client ID.
    public init?(clientID: String) {
        guard clientID.hasSuffix(Self.idSuffix), clientID.count > Self.idSuffix.count else { return nil }
        self.clientID = clientID
    }

    /// The URL scheme Google redirects to.
    var redirectScheme: String {
        "com.googleusercontent.apps." + clientID.dropLast(Self.idSuffix.count)
    }

    var redirectURI: String { redirectScheme + ":/oauth2redirect" }

    /// The page the owner signs in on. `prompt=consent` makes Google send a refresh token on every sign-in, not only the first.
    func authorizationURL(challenge: String, state: String) -> URL {
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: googleDriveScope),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "prompt", value: "consent"),
        ]
        return components.url!
    }

    /// The request that trades a sign-in code for tokens.
    func codeRequest(code: String, verifier: String) -> URLRequest {
        tokenRequest([
            "client_id": clientID,
            "code": code,
            "code_verifier": verifier,
            "grant_type": "authorization_code",
            "redirect_uri": redirectURI,
        ])
    }

    /// The request that trades a refresh token for a new access token.
    func refreshRequest(refreshToken: String) -> URLRequest {
        tokenRequest([
            "client_id": clientID,
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
        ])
    }

    private func tokenRequest(_ fields: [String: String]) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(formEncoded(fields).utf8)
        return request
    }
}

/// A PKCE verifier and its S256 challenge.
struct PKCEPair: Equatable {
    let verifier: String
    let challenge: String

    /// Pairs `verifier` with its challenge.
    init(verifier: String) {
        self.verifier = verifier
        challenge = base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    /// A new pair from 32 random bytes.
    static func random() -> PKCEPair {
        PKCEPair(verifier: randomURLSafeString())
    }
}

/// A random string from 32 bytes, safe to put in a URL.
func randomURLSafeString() -> String {
    var bytes = [UInt8](repeating: 0, count: 32)
    guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
        preconditionFailure("The system random source failed.")
    }
    return base64URL(Data(bytes))
}

private func base64URL(_ data: Data) -> String {
    data.base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}

private func formEncoded(_ fields: [String: String]) -> String {
    var allowed = CharacterSet.alphanumerics
    allowed.insert(charactersIn: "-._~")
    return fields.sorted { $0.key < $1.key }
        .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }
        .joined(separator: "&")
}

/// Takes the sign-in code from the redirect, after checking it answers this attempt.
func authorizationCode(fromCallback url: URL, state: String) throws(GoogleError) -> String {
    let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    let value = { (name: String) in items.first { $0.name == name }?.value }
    if let error = value("error") {
        throw error == "access_denied" ? .cancelled : .signInFailed(shortGoogleCode(error))
    }
    guard value("state") == state, let code = value("code"), !code.isEmpty else {
        throw .signInFailed("bad_redirect")
    }
    return code
}

/// `code` if it looks like one of Google's error codes, so a surprise answer can't put anything else in an error.
func shortGoogleCode(_ code: String?) -> String {
    guard let code, code.count <= 40, code.allSatisfy({ $0.isASCII && ($0.isLowercase || $0 == "_") }) else {
        return "unknown"
    }
    return code
}

/// Google's answer from the token endpoint.
struct GoogleTokenResponse: Decodable {
    let accessToken: String
    let expiresIn: TimeInterval
    let refreshToken: String?
    let scope: String?
    /// Sent when Google limits how long the refresh token lasts.
    let refreshTokenExpiresIn: TimeInterval?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case expiresIn = "expires_in"
        case refreshToken = "refresh_token"
        case scope
        case refreshTokenExpiresIn = "refresh_token_expires_in"
    }
}

/// Google's error answer from the token endpoint.
struct GoogleTokenFailure: Decodable {
    let error: String
}

/// The tokens Lectern keeps between launches.
public struct GoogleTokens: Codable, Equatable, Sendable {
    /// The short-lived token sent to Drive.
    public var accessToken: String
    /// When `accessToken` stops working.
    public var accessTokenExpiry: Date
    /// The token that gets new access tokens.
    public var refreshToken: String
    /// When the owner last finished signing in, for working out how long Google keeps a sign-in.
    public var signedInAt: Date
    /// How long Google said the refresh token lasts, in seconds, if it said.
    public var refreshTokenLifetime: TimeInterval?

    /// Creates a set of tokens.
    public init(
        accessToken: String,
        accessTokenExpiry: Date,
        refreshToken: String,
        signedInAt: Date,
        refreshTokenLifetime: TimeInterval? = nil
    ) {
        self.accessToken = accessToken
        self.accessTokenExpiry = accessTokenExpiry
        self.refreshToken = refreshToken
        self.signedInAt = signedInAt
        self.refreshTokenLifetime = refreshTokenLifetime
    }
}
