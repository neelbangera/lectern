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

    @Test("Latest release JSON returns a newer matching zip and checksum URL")
    func parsesNewerRelease() throws {
        let json = Data(#"""
        {
          "tag_name": "v0.2.0",
          "html_url": "https://github.com/neelbangera/lectern/releases/tag/v0.2.0",
          "draft": false,
          "prerelease": false,
          "assets": [
            {
              "name": "Lectern-0.2.0-macos-arm64.dmg",
              "browser_download_url": "https://github.com/neelbangera/lectern/releases/download/v0.2.0/Lectern-0.2.0-macos-arm64.dmg"
            },
            {
              "name": "Lectern-0.2.0-macos-arm64.zip",
              "browser_download_url": "https://github.com/neelbangera/lectern/releases/download/v0.2.0/Lectern-0.2.0-macos-arm64.zip"
            },
            {
              "name": "SHA256SUMS.txt",
              "browser_download_url": "https://github.com/neelbangera/lectern/releases/download/v0.2.0/SHA256SUMS.txt"
            }
          ]
        }
        """#.utf8)

        let parsed = try GitHubReleaseParser.parseLatest(data: json, currentVersion: "0.1.0", architecture: "arm64")
        let release = try #require(parsed)
        #expect(release.version == "0.2.0")
        #expect(release.zipName == "Lectern-0.2.0-macos-arm64.zip")
        #expect(release.checksumsURL?.lastPathComponent == "SHA256SUMS.txt")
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
            {"name": "Lectern-0.2.0-macos-arm64.zip", "browser_download_url": "https://github.com/neelbangera/lectern/releases/download/v0.2.0/Lectern-0.2.0-macos-arm64.zip"}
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
            {"name": "Lectern-0.2.0-macos-arm64.zip", "browser_download_url": "https://evil.example/Lectern.zip"}
          ]
        }
        """#.utf8)
        #expect(try GitHubReleaseParser.parseLatest(data: unsafeHost, currentVersion: "0.1.0", architecture: "arm64") == nil)
    }

    @Test("SHA256SUMS parsing and file digest verification match")
    func checksumParsingAndHashing() throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "Lectern-0.2.0-macos-arm64.zip")
        try Data("hello lectern".utf8).write(to: file)

        let digest = try SHA256Checksum.digest(of: file)
        #expect(digest.count == 64)

        let sums = """
        \(String(repeating: "0", count: 64))  Lectern-0.2.0-macos-arm64.dmg
        \(digest.uppercased())  Lectern-0.2.0-macos-arm64.zip
        """
        #expect(SHA256Checksum.expectedDigest(in: sums, forFile: "Lectern-0.2.0-macos-arm64.zip") == digest)
        #expect(SHA256Checksum.expectedDigest(in: sums, forFile: "missing.zip") == nil)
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
            zipURL: URL(string: "https://github.com/neelbangera/lectern/releases/download/v0.2.0/Lectern-0.2.0-macos-arm64.zip")!,
            zipName: "Lectern-0.2.0-macos-arm64.zip",
            checksumsURL: URL(string: "https://github.com/neelbangera/lectern/releases/download/v0.2.0/SHA256SUMS.txt")!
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
