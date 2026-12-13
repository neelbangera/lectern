import Foundation
import Testing
import LecternSlides

@Suite("Google token file")
struct GoogleTokenFileTests {
    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("lectern-tokens-\(UUID().uuidString)", isDirectory: true)

    @Test func savesLoadsAndDeletes() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = GoogleTokenFile(file: folder.appendingPathComponent("credentials/google-drive.json"))
        let tokens = GoogleTokens(
            accessToken: "FAKE-ACCESS",
            accessTokenExpiry: Date(timeIntervalSince1970: 1_000),
            refreshToken: "FAKE-REFRESH",
            signedInAt: Date(timeIntervalSince1970: 0)
        )
        #expect(store.load() == nil)
        store.save(tokens)
        #expect(store.load() == tokens)
        let permissions = try FileManager.default.attributesOfItem(atPath: store.file.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)
        store.delete()
        #expect(store.load() == nil)
    }

    @Test func clientConfigSavesLoadsValidatesAndDeletes() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let config = GoogleClientConfigFile(file: folder.appendingPathComponent("config/google-oauth.json"))
        #expect(config.loadClientID() == nil)
        #expect(throws: GoogleError.notConfigured) {
            try config.saveClientID("not-a-google-id")
        }
        try config.saveClientID("  test-client-123.apps.googleusercontent.com  ")
        #expect(config.loadClientID() == "test-client-123.apps.googleusercontent.com")
        let permissions = try FileManager.default.attributesOfItem(atPath: config.file.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)
        try config.saveClientID(nil)
        #expect(config.loadClientID() == nil)
    }
}
