import Compression
import CryptoKit
import Foundation
@testable import LecternLeccap
import Testing

@Suite struct BrowserCookiesTests {
    @Test func chromiumValuesDecryptWithAndWithoutTheHostHash() throws {
        let key = try chromiumKey(password: Data("fake-safe-storage".utf8))
        let host = Data(SHA256.hash(data: Data("okta.umich.edu".utf8)))
        let newer = try Data("v10".utf8) + chromiumAES(host + Data("fake-value".utf8), key: key, encrypt: true)
        let older = try Data("v10".utf8) + chromiumAES(Data("fake-value".utf8), key: key, encrypt: true)
        #expect(try decryptChromiumValue(newer, key: key, databaseVersion: 24) == "fake-value")
        #expect(try decryptChromiumValue(older, key: key, databaseVersion: 23) == "fake-value")
    }

    @Test func aValueWithoutTheVersionPrefixIsRefused() throws {
        let key = try chromiumKey(password: Data("fake".utf8))
        #expect(throws: BrowserCookieError.self) { try decryptChromiumValue(Data("plain".utf8), key: key, databaseVersion: 24) }
    }

    @Test func onlySignInHostsAreRead() {
        #expect(isSignInHost("okta.umich.edu"))
        #expect(isSignInHost(".umich.instructure.com"))
        #expect(isSignInHost("leccap.engin.umich.edu"))
        #expect(!isSignInHost(".umich.edu"))
        #expect(!isSignInHost("umgpt.umich.edu"))
    }

    @Test func chromiumTimesRoundTrip() {
        let date = Date(timeIntervalSince1970: 1_790_000_000)
        #expect(chromiumDate(chromiumTime(date)) == date)
    }

    @Test func braveComesFirstThenTheDefaultBrowser() {
        let order = BrowserCookieSource.ordered(defaultBrowserID: "org.mozilla.firefox").map(\.name)
        #expect(order.prefix(2) == ["Brave", "Firefox"])
        #expect(order.count == BrowserCookieSource.all.count)
        #expect(BrowserCookieSource.ordered(defaultBrowserID: "com.brave.Browser").map(\.name) == BrowserCookieSource.all.map(\.name))
    }

    @Test func preferredSignInBrowserUsesDefaultChromiumThenBraveThenBuiltIn() {
        let chrome = BrowserCookieSource.preferredSignInBrowser(
            defaultBrowserID: "com.google.Chrome",
            isInstalled: { $0 == "com.google.Chrome" || $0 == "com.brave.Browser" }
        )
        #expect(chrome?.name == "Chrome")

        let braveFallback = BrowserCookieSource.preferredSignInBrowser(
            defaultBrowserID: "com.apple.Safari",
            isInstalled: { $0 == "com.brave.Browser" }
        )
        #expect(braveFallback?.name == "Brave")

        let builtIn = BrowserCookieSource.preferredSignInBrowser(
            defaultBrowserID: "com.apple.Safari",
            isInstalled: { $0 == "com.google.Chrome" }
        )
        #expect(builtIn == nil)
    }

    @Test func mozLz4Decodes() throws {
        let json = Data(#"{"cookies":[{"host":"okta.umich.edu","name":"idx","value":"fake","path":"/"}]}"#.utf8)
        var block = Data(count: json.count + 64)
        let blockCount = block.count
        let written = block.withUnsafeMutableBytes { out in
            json.withUnsafeBytes { input in
                compression_encode_buffer(
                    out.baseAddress!.assumingMemoryBound(to: UInt8.self), blockCount,
                    input.baseAddress!.assumingMemoryBound(to: UInt8.self), json.count, nil, COMPRESSION_LZ4_RAW
                )
            }
        }
        var size = UInt32(json.count).littleEndian
        let file = Data("mozLz40\0".utf8) + Data(bytes: &size, count: 4) + block.prefix(written)
        #expect(decodeMozLz4(file) == json)
        #expect(decodeMozLz4(Data("not a session file".utf8)) == nil)
    }

    @Test func cookiesKeepTheirFlags() throws {
        let session = try #require(makeCookie(
            domain: ".umich.instructure.com", name: "fake", value: "v", path: "/", expires: nil,
            secure: true, httpOnly: true, sameSite: 1
        ))
        #expect(session.isSessionOnly)
        #expect(session.isSecure)
        #expect(session.isHTTPOnly)
        #expect(session.sameSitePolicy == .sameSiteLax)
    }
}
