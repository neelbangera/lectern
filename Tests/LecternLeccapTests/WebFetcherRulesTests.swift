import Foundation
import Testing
@testable import LecternLeccap

@Test func decodesFetchResult() throws {
    let json = #"{"status":429,"url":"https://leccap.example.invalid/page","body":"héllo"}"#
    let response = try #require(decodeFetchResult(json))
    #expect(response.statusCode == 429)
    #expect(response.finalURL == URL(string: "https://leccap.example.invalid/page"))
    #expect(String(decoding: response.body, as: UTF8.self) == "héllo")
}

@Test func unreadableFetchResultIsNil() {
    #expect(decodeFetchResult("not json") == nil)
    #expect(decodeFetchResult(#"{"status":200}"#) == nil)
}

@Test func fetchResultKeepsHeaders() throws {
    let json = #"{"status":429,"url":"https://leccap.example.invalid/page","headers":{"retry-after":"3","content-type":"text/plain"},"body":""}"#
    let response = try #require(decodeFetchResult(json))
    #expect(response.headers == ["retry-after": "3", "content-type": "text/plain"])
}

@Test func fetchResultWithoutHeadersHasNone() throws {
    let json = #"{"status":200,"url":"https://leccap.example.invalid/page","body":""}"#
    let response = try #require(decodeFetchResult(json))
    #expect(response.headers.isEmpty)
}

@Test func onlyCanvasToolPagesAreLaunched() throws {
    let tool = try #require(URL(string: "https://umich.instructure.com/courses/100001/external_tools/1262"))
    let tabs = try #require(URL(string: "https://umich.instructure.com/api/v1/courses/100001/tabs"))
    let otherHost = try #require(URL(string: "https://example.invalid/courses/100001/external_tools/1262"))
    #expect(isToolLaunch(tool))
    #expect(!isToolLaunch(tabs))
    #expect(!isToolLaunch(otherHost))
}

@Test func launchTurnsOffCanvasFrame() throws {
    let tool = try #require(URL(string: "https://umich.instructure.com/courses/100001/external_tools/1262"))
    #expect(fullWindowLaunchURL(tool).query == "display=borderless")
}

@Test func canvasAPI401MeansSignedOut() throws {
    let api = try #require(URL(string: "https://umich.instructure.com/api/v1/users/self"))
    let page = try #require(URL(string: "https://umich.instructure.com/courses/100001"))
    let leccap = try #require(URL(string: "https://leccap.engin.umich.edu/api/thing"))
    #expect(isCanvasSignedOut(url: api, statusCode: 401))
    #expect(!isCanvasSignedOut(url: api, statusCode: 200))
    #expect(!isCanvasSignedOut(url: page, statusCode: 401))
    #expect(!isCanvasSignedOut(url: leccap, statusCode: 401))
}

@Test func originDropsPathAndQuery() throws {
    let url = try #require(URL(string: "https://leccap.engin.umich.edu/leccap/player/api/product/?rk=key"))
    #expect(originURL(of: url) == URL(string: "https://leccap.engin.umich.edu/"))
    #expect(originURL(of: nil) == nil)
}

@Test func cookiesSurviveEncoding() throws {
    let cookie = try #require(HTTPCookie(properties: [
        .domain: "canvas.example.invalid",
        .path: "/",
        .name: "session",
        .value: "fake-value",
        .secure: "TRUE",
    ]))
    let data = try #require(encodeCookies([cookie]))
    let decoded = try #require(decodeCookies(data).first)
    #expect(decoded.name == "session")
    #expect(decoded.value == "fake-value")
    #expect(decoded.domain == "canvas.example.invalid")
    #expect(decoded.isSecure)
    #expect(decoded.isSessionOnly)
}

@Test func unreadableCookieDataIsEmpty() {
    #expect(decodeCookies(Data("not a property list".utf8)).isEmpty)
}
