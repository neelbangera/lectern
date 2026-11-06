import Foundation
import Testing
@testable import LecternLeccap

@Suite("Session cookie file")
struct SessionCookieVaultTests {
    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("lectern-vault-\(UUID().uuidString)", isDirectory: true)

    private var vault: SessionCookieVault {
        SessionCookieVault(file: folder.appendingPathComponent("credentials/umich-session.plist"))
    }

    private func cookie() -> HTTPCookie {
        HTTPCookie(properties: [.name: "sid", .value: "FAKE", .domain: "example.invalid", .path: "/"])!
    }

    @Test func savesLoadsAndDeletes() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(vault.load().isEmpty)
        vault.save([cookie()])
        #expect(vault.load().map(\.value) == ["FAKE"])
        vault.delete()
        #expect(vault.load().isEmpty)
    }

    @Test func onlyTheOwnerCanRead() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        vault.save([cookie()])
        let manager = FileManager.default
        let filePermissions = try manager.attributesOfItem(atPath: vault.file.path)[.posixPermissions] as? Int
        let folderPermissions = try manager.attributesOfItem(atPath: vault.file.deletingLastPathComponent().path)[.posixPermissions] as? Int
        #expect(filePermissions == 0o600)
        #expect(folderPermissions == 0o700)
    }
}
