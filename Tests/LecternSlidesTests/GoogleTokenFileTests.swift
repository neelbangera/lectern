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
}
