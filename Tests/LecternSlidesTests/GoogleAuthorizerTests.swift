import Foundation
import Testing
@testable import LecternSlides

@Suite("Google sign-in")
struct GoogleAuthorizerTests {
    private func authorizer(
        store: FakeTokenStore = FakeTokenStore(),
        transport: FakeGoogleTransport,
        web: FakeWebSignIn = FakeWebSignIn(),
        now: Date = fixedDate()
    ) -> GoogleAuthorizer {
        GoogleAuthorizer(client: testClient(), store: store, transport: transport, web: web, now: { now })
    }

    @Test func pkceChallengeMatchesTheRFCExample() {
        // RFC 7636, appendix B.
        let pair = PKCEPair(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        #expect(pair.challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    @Test func randomPairsDiffer() {
        #expect(PKCEPair.random().verifier != PKCEPair.random().verifier)
        #expect(PKCEPair.random().verifier.count == 43)
    }

    @Test func clientRejectsSomethingThatIsNotAClientID() {
        #expect(GoogleOAuthClient(clientID: "YOUR-CLIENT-ID") == nil)
        #expect(GoogleOAuthClient(clientID: ".apps.googleusercontent.com") == nil)
    }

    @Test func redirectUsesTheReversedClientScheme() {
        #expect(testClient().redirectScheme == "com.googleusercontent.apps.test")
        #expect(testClient().redirectURI == "com.googleusercontent.apps.test:/oauth2redirect")
    }

    @Test func authorizationURLAsksForReadOnlyDriveWithPKCE() throws {
        let url = testClient().authorizationURL(challenge: "the-challenge", state: "the-state")
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let fields = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        #expect(fields["scope"] == "https://www.googleapis.com/auth/drive.readonly")
        #expect(fields["code_challenge"] == "the-challenge")
        #expect(fields["code_challenge_method"] == "S256")
        #expect(fields["state"] == "the-state")
        #expect(fields["response_type"] == "code")
    }

    @Test func callbackWithTheWrongStateIsRefused() {
        let url = URL(string: "com.googleusercontent.apps.test:/oauth2redirect?code=c&state=other")!
        #expect(throws: GoogleError.signInFailed("bad_redirect")) {
            try authorizationCode(fromCallback: url, state: "mine")
        }
    }

    @Test func callbackWithDeniedAccessCountsAsCancelled() {
        let url = URL(string: "com.googleusercontent.apps.test:/oauth2redirect?error=access_denied&state=mine")!
        #expect(throws: GoogleError.cancelled) {
            try authorizationCode(fromCallback: url, state: "mine")
        }
    }

    @Test func signInTradesTheCodeAndSavesTheTokens() async throws {
        let store = FakeTokenStore()
        let transport = FakeGoogleTransport { _ in (tokenBody(refresh: "new-refresh"), 200) }
        let auth = authorizer(store: store, transport: transport)

        try await auth.signIn()

        let saved = try #require(store.load())
        #expect(saved.refreshToken == "new-refresh")
        #expect(saved.signedInAt == fixedDate())
        let fields = formFields(try #require(transport.requests.first))
        #expect(fields["code"] == "the-code")
        #expect(fields["grant_type"] == "authorization_code")
        #expect(fields["code_verifier"]?.count == 43)
        #expect(fields["client_secret"] == nil)
        #expect(try await auth.accessToken() == "new-access")
    }

    @Test func signInWithoutAClientIDSaysSo() async {
        let auth = GoogleAuthorizer(
            client: nil,
            store: FakeTokenStore(),
            transport: FakeGoogleTransport { _ in (Data(), 200) },
            web: FakeWebSignIn()
        )
        await #expect(throws: GoogleError.notConfigured) { try await auth.signIn() }
    }

    @Test func signInWithoutDriveAccessSavesNothing() async {
        let store = FakeTokenStore()
        let transport = FakeGoogleTransport { _ in (tokenBody(refresh: "r", scope: "openid"), 200) }
        let auth = authorizer(store: store, transport: transport)
        await #expect(throws: GoogleError.readOnlyAccessNotGranted) { try await auth.signIn() }
        #expect(store.load() == nil)
    }

    @Test func aFreshTokenIsUsedWithoutARefresh() async throws {
        let transport = FakeGoogleTransport { _ in (Data(), 500) }
        let auth = authorizer(store: FakeTokenStore(sampleTokens(now: fixedDate())), transport: transport)
        #expect(try await auth.accessToken() == "old-access")
        #expect(transport.requests.isEmpty)
    }

    @Test func anExpiredTokenRefreshesAndKeepsTheRefreshToken() async throws {
        let store = FakeTokenStore(sampleTokens(now: fixedDate()))
        let transport = FakeGoogleTransport { _ in (tokenBody(), 200) }
        let auth = authorizer(store: store, transport: transport, now: fixedDate().addingTimeInterval(7_200))

        #expect(try await auth.accessToken() == "new-access")

        #expect(formFields(try #require(transport.requests.first))["grant_type"] == "refresh_token")
        #expect(store.load()?.refreshToken == "old-refresh")
        #expect(store.load()?.signedInAt == fixedDate())
    }

    @Test func aTokenAboutToExpireCountsAsExpired() async throws {
        let store = FakeTokenStore(sampleTokens(now: fixedDate()))
        let transport = FakeGoogleTransport { _ in (tokenBody(), 200) }
        let auth = authorizer(store: store, transport: transport, now: fixedDate().addingTimeInterval(3_590))
        #expect(try await auth.accessToken() == "new-access")
    }

    @Test func aRejectedTokenIsReplacedEvenBeforeItsExpiry() async throws {
        let store = FakeTokenStore(sampleTokens(now: fixedDate()))
        let transport = FakeGoogleTransport { _ in (tokenBody(), 200) }
        let auth = authorizer(store: store, transport: transport)
        #expect(try await auth.accessToken(replacing: "old-access") == "new-access")
    }

    @Test func parallelCallersShareOneRefresh() async throws {
        let store = FakeTokenStore(sampleTokens(now: fixedDate()))
        let transport = FakeGoogleTransport { _ in
            try await Task.sleep(for: .milliseconds(50))
            return (tokenBody(), 200)
        }
        let auth = authorizer(store: store, transport: transport, now: fixedDate().addingTimeInterval(7_200))

        async let first = auth.accessToken()
        async let second = auth.accessToken()
        let tokens = try await [first, second]

        #expect(tokens == ["new-access", "new-access"])
        #expect(transport.requests.count == 1)
    }

    @Test func invalidGrantAsksForASignInAndKeepsTheTokens() async {
        let store = FakeTokenStore(sampleTokens(now: fixedDate()))
        let transport = FakeGoogleTransport { _ in (Data(#"{"error":"invalid_grant"}"#.utf8), 400) }
        let auth = authorizer(store: store, transport: transport, now: fixedDate().addingTimeInterval(7_200))

        await #expect(throws: GoogleError.signInNeeded) { try await auth.accessToken() }

        #expect(store.load() != nil)
        await #expect(throws: GoogleError.signInNeeded) { try await auth.accessToken() }
        #expect(transport.requests.count == 2)
    }

    @Test func aRefusedTokenWorksAgainIfGoogleAcceptsItLater() async throws {
        let refused = Refusals(count: 1)
        let store = FakeTokenStore(sampleTokens(now: fixedDate()))
        let transport = FakeGoogleTransport { _ in
            refused.takeOne() ? (Data(#"{"error":"invalid_grant"}"#.utf8), 400) : (tokenBody(), 200)
        }
        let auth = authorizer(store: store, transport: transport, now: fixedDate().addingTimeInterval(7_200))

        await #expect(throws: GoogleError.signInNeeded) { try await auth.accessToken() }

        #expect(try await auth.accessToken() == "new-access")
    }

    @Test func aNewSignInReplacesRefusedTokens() async throws {
        let store = FakeTokenStore(sampleTokens(now: fixedDate()))
        let transport = FakeGoogleTransport { request in
            formFields(request)["grant_type"] == "refresh_token"
                ? (Data(#"{"error":"invalid_grant"}"#.utf8), 400)
                : (tokenBody(refresh: "new-refresh"), 200)
        }
        let auth = authorizer(store: store, transport: transport, now: fixedDate().addingTimeInterval(7_200))

        await #expect(throws: GoogleError.signInNeeded) { try await auth.accessToken() }
        try await auth.signIn()

        #expect(store.load()?.refreshToken == "new-refresh")
    }

    @Test func aPassingFailureKeepsTheSignIn() async {
        let store = FakeTokenStore(sampleTokens(now: fixedDate()))
        let transport = FakeGoogleTransport { _ in throw GoogleError.network }
        let auth = authorizer(store: store, transport: transport, now: fixedDate().addingTimeInterval(7_200))

        await #expect(throws: GoogleError.network) { try await auth.accessToken() }
        #expect(store.load() != nil)
    }

    @Test func signOutForgetsTheTokens() async {
        let store = FakeTokenStore(sampleTokens(now: fixedDate()))
        let auth = authorizer(store: store, transport: FakeGoogleTransport { _ in (Data(), 200) })

        await auth.signOut()

        #expect(store.load() == nil)
        await #expect(throws: GoogleError.signInNeeded) { try await auth.accessToken() }
    }

    @Test func aSurpriseErrorCodeNeverReachesTheMessage() {
        #expect(shortGoogleCode("invalid_client") == "invalid_client")
        #expect(shortGoogleCode("ya29.a-token") == "unknown")
        #expect(shortGoogleCode(nil) == "unknown")
    }
}
