import Foundation
import Testing
@testable import LecternLeccap

@Test func oktaSignInPageMeansExpired() throws {
    let body = try fixtureText("okta-redirect.html")
    #expect(isSessionExpired(responseBody: body, finalURL: nil))
}

@Test func redirectToOktaHostMeansExpired() {
    let url = URL(string: "https://okta.example.invalid/oauth2/default/v1/authorize?client_id=FAKE")
    #expect(isSessionExpired(responseBody: "", finalURL: url))
}

@Test func leccapSitePageIsNotExpired() throws {
    let body = try fixtureText("site-page-101.html")
    let url = URL(string: "https://leccap.example.invalid/leccap/site/testsitekey0000000")
    #expect(!isSessionExpired(responseBody: body, finalURL: url))
}

@Test func mentionOfOktaWithoutAnOktaURLIsNotExpired() {
    #expect(!isSessionExpired(responseBody: "Sign in with Okta to continue", finalURL: nil))
}
