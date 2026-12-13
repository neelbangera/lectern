import Foundation
import Testing
@testable import LecternApp

@Suite("App updater")
struct AppUpdaterTests {
    @Test("Version strings parse and compare numerically")
    func versionComparison() throws {
        let v01 = try #require(AppVersion("0.1.0"))
        let v02 = try #require(AppVersion("v0.2.0"))
        let v010 = try #require(AppVersion("0.10.0"))
        let v10 = try #require(AppVersion("1.0"))
        let v100 = try #require(AppVersion("v1.0.0"))

        #expect(v01 < v02)
        #expect(v02 < v010)
        #expect(v010 < v10)
        #expect(v10 == v100)
        #expect(AppVersion("") == nil)
        #expect(AppVersion("0.1.0-beta") == nil)
        #expect(AppVersion("abc") == nil)
    }

    @Test("Latest release JSON returns a newer matching dmg and GitHub SHA-256 digest")
    func parsesNewerRelease() throws {
        let digestHex = String(repeating: "a", count: 64)
        let json = Data("""
        {
          "tag_name": "v0.2.0",
          "html_url": "https://github.com/neelbangera/lectern/releases/tag/v0.2.0",
          "draft": false,
          "prerelease": false,
          "assets": [
            {
              "name": "Lectern-0.2.0-macos-arm64.dmg",
              "digest": "sha256:\(digestHex.uppercased())",
              "browser_download_url": "https://github.com/neelbangera/lectern/releases/download/v0.2.0/Lectern-0.2.0-macos-arm64.dmg"
            }
          ]
        }
        """.utf8)

        let parsed = try GitHubReleaseParser.parseLatest(data: json, currentVersion: "0.1.0", architecture: "arm64")
        let release = try #require(parsed)
        #expect(release.version == "0.2.0")
        #expect(release.dmgName == "Lectern-0.2.0-macos-arm64.dmg")
        #expect(release.sha256Digest == digestHex)
        #expect(try GitHubReleaseParser.parseLatest(data: json, currentVersion: "0.2.0", architecture: "arm64") == nil)
        #expect(try GitHubReleaseParser.parseLatest(data: json, currentVersion: "0.3.0", architecture: "arm64") == nil)
    }

    @Test("Drafts, prereleases, and non-GitHub download URLs are ignored")
    func ignoresDraftsPrereleasesAndUnsafeURLs() throws {
        let prerelease = Data(#"""
        {
          "tag_name": "v0.2.0",
          "html_url": "https://github.com/neelbangera/lectern/releases/tag/v0.2.0",
          "draft": false,
          "prerelease": true,
          "assets": [
            {"name": "Lectern-0.2.0-macos-arm64.dmg", "browser_download_url": "https://github.com/neelbangera/lectern/releases/download/v0.2.0/Lectern-0.2.0-macos-arm64.dmg"}
          ]
        }
        """#.utf8)
        #expect(try GitHubReleaseParser.parseLatest(data: prerelease, currentVersion: "0.1.0", architecture: "arm64") == nil)

        let unsafeHost = Data(#"""
        {
          "tag_name": "v0.2.0",
          "html_url": "https://github.com/neelbangera/lectern/releases/tag/v0.2.0",
          "draft": false,
          "prerelease": false,
          "assets": [
            {"name": "Lectern-0.2.0-macos-arm64.dmg", "browser_download_url": "https://evil.example/Lectern.dmg"}
          ]
        }
        """#.utf8)
        #expect(try GitHubReleaseParser.parseLatest(data: unsafeHost, currentVersion: "0.1.0", architecture: "arm64") == nil)
    }

    @Test("GitHub SHA-256 digest parsing and file digest verification match")
    func checksumParsingAndHashing() throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Lectern-0.2.0-macos-arm64.dmg")
        try Data("hello lectern".utf8).write(to: file)

        let digest = try SHA256Checksum.digest(of: file)
        #expect(digest.count == 64)

        #expect(SHA256Checksum.parseGitHubDigest("sha256:\(digest.uppercased())") == digest)
        #expect(SHA256Checksum.parseGitHubDigest("SHA256:\(digest)") == digest)
        #expect(SHA256Checksum.parseGitHubDigest("sha512:\(digest)") == nil)
        #expect(SHA256Checksum.parseGitHubDigest("sha256:tooshort") == nil)
        #expect(SHA256Checksum.parseGitHubDigest(nil) == nil)
    }

    @Test("DMG extraction mounts read-only, copies Lectern.app, and detaches")
    func extractsAppFromDMG() throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }

        let staging = folder.appending(path: "staging", directoryHint: .isDirectory)
        let marker = staging.appending(path: "Lectern.app/Contents/MacOS/Lectern")
        try FileManager.default.createDirectory(at: marker.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: marker)

        let dmg = folder.appending(path: "Lectern-test.dmg")
        let create = Process()
        create.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        create.arguments = ["create", "-volname", "Lectern Test", "-srcfolder", staging.path, "-ov", "-format", "UDZO", dmg.path]
        create.standardOutput = FileHandle.nullDevice
        create.standardError = FileHandle.nullDevice
        try create.run()
        create.waitUntilExit()
        #expect(create.terminationStatus == 0)

        let unpacked = folder.appending(path: "unpacked", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: unpacked, withIntermediateDirectories: true)
        let extracted = try GitHubAppUpdater.extractApp(fromDMG: dmg, into: unpacked)
        let extractedMarker = extracted.appending(path: "Contents/MacOS/Lectern")
        #expect(try Data(contentsOf: extractedMarker) == Data("#!/bin/sh\n".utf8))
    }

    @Test("AppModel surfaces an available update banner and supports dismissal")
    @MainActor
    func modelShowsAndDismissesUpdateBanner() async {
        struct StubUpdater: UpdateChecking {
            let currentVersion = "0.1.0"
            let result: Result<AvailableRelease?, Error>
            func checkForUpdate() async throws -> AvailableRelease? { try result.get() }
            @MainActor func install(_ release: AvailableRelease) async throws {}
        }

        let release = AvailableRelease(
            version: "0.2.0",
            releaseURL: URL(string: "https://github.com/neelbangera/lectern/releases/tag/v0.2.0")!,
            dmgURL: URL(string: "https://github.com/neelbangera/lectern/releases/download/v0.2.0/Lectern-0.2.0-macos-arm64.dmg")!,
            dmgName: "Lectern-0.2.0-macos-arm64.dmg",
            sha256Digest: String(repeating: "a", count: 64)
        )

        let (model, defaults) = makeTestModel(updater: StubUpdater(result: .success(release)))
        defer { defaults.remove() }

        await model.checkForUpdates(userInitiated: false)
        #expect(model.availableUpdate == release)
        #expect(model.banners == [.updateAvailable(release)])

        model.dismissAvailableUpdate()
        #expect(model.availableUpdate == nil)
        #expect(model.banners.isEmpty)

        // Automatic check stays quiet on network error; user-initiated check reports it.
        let (offlineModel, offlineDefaults) = makeTestModel(updater: StubUpdater(result: .failure(AppUpdateError.network)))
        defer { offlineDefaults.remove() }
        await offlineModel.checkForUpdates(userInitiated: false)
        #expect(offlineModel.updateStatusMessage == nil)
        await offlineModel.checkForUpdates(userInitiated: true)
        #expect(offlineModel.updateStatusMessage == AppUpdateError.network.errorDescription)
    }
}
