import AppKit
import CryptoKit
import Foundation

/// Semantic version parsed from a bundle version or GitHub release tag (such as `0.1.0` or `v0.2.0`).
struct AppVersion: Comparable, Equatable, Sendable, CustomStringConvertible {
    let parts: [Int]

    /// Parses a version string with an optional leading `v`, or returns nil if it isn't dot-separated non-negative integers.
    init?(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = trimmed.hasPrefix("v") || trimmed.hasPrefix("V") ? String(trimmed.dropFirst()) : trimmed
        guard !stripped.isEmpty else { return nil }
        let pieces = stripped.split(separator: ".", omittingEmptySubsequences: false)
        var parsed: [Int] = []
        parsed.reserveCapacity(pieces.count)
        for piece in pieces {
            guard !piece.isEmpty, let value = Int(piece), value >= 0 else { return nil }
            parsed.append(value)
        }
        parts = parsed
    }

    var description: String {
        parts.map(String.init).joined(separator: ".")
    }

    static func == (lhs: AppVersion, rhs: AppVersion) -> Bool {
        let count = max(lhs.parts.count, rhs.parts.count)
        for index in 0..<count {
            let a = index < lhs.parts.count ? lhs.parts[index] : 0
            let b = index < rhs.parts.count ? rhs.parts[index] : 0
            if a != b { return false }
        }
        return true
    }

    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        let count = max(lhs.parts.count, rhs.parts.count)
        for index in 0..<count {
            let a = index < lhs.parts.count ? lhs.parts[index] : 0
            let b = index < rhs.parts.count ? rhs.parts[index] : 0
            if a != b { return a < b }
        }
        return false
    }
}

/// A newer release published on GitHub Releases.
struct AvailableRelease: Equatable, Hashable, Sendable {
    /// Version string without a leading `v`, such as `0.2.0`.
    let version: String
    /// The GitHub release page for release notes or manual download.
    let releaseURL: URL
    /// The `.zip` asset containing `Lectern.app`.
    let zipURL: URL
    /// The `.zip` asset's filename (used to look up its digest in `SHA256SUMS.txt`).
    let zipName: String
    /// The `SHA256SUMS.txt` asset URL, required before automatic replacement.
    let checksumsURL: URL?
}

/// Errors from checking for or installing an app update.
enum AppUpdateError: LocalizedError, Equatable, Sendable {
    case network
    case unreadableRelease
    case missingChecksum
    case checksumMismatch
    case invalidArchive
    case notInstallable

    var errorDescription: String? {
        switch self {
        case .network: "Couldn't reach GitHub to check for updates."
        case .unreadableRelease: "GitHub returned a release Lectern couldn't read."
        case .missingChecksum: "This release has no SHA256SUMS.txt file. Download it from GitHub instead."
        case .checksumMismatch: "The downloaded update failed its SHA-256 verification and was discarded."
        case .invalidArchive: "The downloaded archive didn't contain a valid Lectern.app."
        case .notInstallable: "Automatic update isn't available for this copy of Lectern. Download from GitHub instead."
        }
    }
}

/// Parses GitHub's `/releases/latest` JSON and enforces HTTPS GitHub host rules on download assets.
enum GitHubReleaseParser {
    private struct ReleasePayload: Decodable {
        struct Asset: Decodable {
            let name: String
            let browserDownloadURL: URL

            enum CodingKeys: String, CodingKey {
                case name
                case browserDownloadURL = "browser_download_url"
            }
        }

        let tagName: String
        let htmlURL: URL
        let draft: Bool
        let prerelease: Bool
        let assets: [Asset]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
            case draft
            case prerelease
            case assets
        }
    }

    /// Returns an `AvailableRelease` when `data` describes a newer stable release than `currentVersion`, or nil when already up to date.
    static func parseLatest(
        data: Data,
        currentVersion: String,
        architecture: String = currentArchitecture
    ) throws -> AvailableRelease? {
        let payload: ReleasePayload
        do {
            payload = try JSONDecoder().decode(ReleasePayload.self, from: data)
        } catch {
            throw AppUpdateError.unreadableRelease
        }
        guard !payload.draft, !payload.prerelease else { return nil }
        guard let latest = AppVersion(payload.tagName),
              let current = AppVersion(currentVersion) else {
            throw AppUpdateError.unreadableRelease
        }
        guard latest > current else { return nil }
        guard isAllowedGitHubURL(payload.htmlURL) else {
            throw AppUpdateError.unreadableRelease
        }

        let archSuffix = "macos-\(architecture).zip"
        let zipAsset = payload.assets.first { $0.name.hasSuffix(archSuffix) }
            ?? payload.assets.first { $0.name.hasSuffix(".zip") && $0.name.contains("macos") }
        guard let zipAsset, isAllowedGitHubURL(zipAsset.browserDownloadURL) else {
            return nil
        }

        let checksumsAsset = payload.assets.first { $0.name == "SHA256SUMS.txt" }
        let checksumsURL = checksumsAsset.flatMap { isAllowedGitHubURL($0.browserDownloadURL) ? $0.browserDownloadURL : nil }

        return AvailableRelease(
            version: latest.description,
            releaseURL: payload.htmlURL,
            zipURL: zipAsset.browserDownloadURL,
            zipName: zipAsset.name,
            checksumsURL: checksumsURL
        )
    }

    /// Only allow HTTPS URLs hosted on GitHub or GitHub's release asset domains.
    static func isAllowedGitHubURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
        return host == "github.com"
            || host == "objects.githubusercontent.com"
            || host == "release-assets.githubusercontent.com"
            || host.hasSuffix(".githubusercontent.com")
    }

    /// The CPU architecture string used in release asset filenames (`arm64` or `x86_64`).
    static var currentArchitecture: String {
        #if arch(arm64)
        "arm64"
        #elseif arch(x86_64)
        "x86_64"
        #else
        "arm64"
        #endif
    }
}

/// SHA-256 parsing (`shasum -a 256` format) and streaming file hashing.
enum SHA256Checksum {
    /// Extracts the 64-character hex digest for `fileName` from `SHA256SUMS.txt`.
    static func expectedDigest(in text: String, forFile fileName: String) -> String? {
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let parts = line.split(maxSplits: 1, whereSeparator: \.isWhitespace)
            guard parts.count == 2 else { continue }
            let hash = parts[0].lowercased()
            var name = parts[1].trimmingCharacters(in: .whitespaces)
            if name.hasPrefix("*") { name.removeFirst() }
            guard name == fileName, hash.count == 64, hash.allSatisfy({ $0.isHexDigit }) else { continue }
            return hash
        }
        return nil
    }

    /// Computes the lowercase hex SHA-256 digest of a file on disk in 64 KB chunks.
    static func digest(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 65_536) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// Service interface for checking and installing app updates. Tests and dev runs inject `NoUpdateChecker`.
protocol UpdateChecking: Sendable {
    /// The running app's version string (for example `0.1.0`).
    var currentVersion: String { get }
    /// Checks for a newer release. Returns nil when up to date.
    func checkForUpdate() async throws -> AvailableRelease?
    /// Downloads, verifies, stages, and schedules replacement of the app bundle, then terminates to relaunch.
    @MainActor func install(_ release: AvailableRelease) async throws
}

/// No-op updater for tests and development runs. Never touches the network or the app bundle.
struct NoUpdateChecker: UpdateChecking {
    let currentVersion: String

    init(currentVersion: String = "0.1.0") {
        self.currentVersion = currentVersion
    }

    func checkForUpdate() async throws -> AvailableRelease? { nil }

    @MainActor func install(_ release: AvailableRelease) async throws {
        throw AppUpdateError.notInstallable
    }
}

/// Checks GitHub Releases for `neelbangera/lectern` and installs verified `.zip` updates in place.
struct GitHubAppUpdater: UpdateChecking {
    /// UserDefaults key for automatic launch update checks (enabled by default).
    static let automaticCheckKey = "checkForUpdatesAutomatically"
    /// Default GitHub repository hosting Lectern releases.
    static let defaultRepository = "neelbangera/lectern"

    let repository: String
    let currentVersion: String

    init(
        repository: String = GitHubAppUpdater.defaultRepository,
        currentVersion: String = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "0.1.0"
    ) {
        self.repository = repository
        self.currentVersion = currentVersion
    }

    static func automaticChecksEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: automaticCheckKey) as? Bool ?? true
    }

    func checkForUpdate() async throws -> AvailableRelease? {
        guard let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest") else {
            throw AppUpdateError.network
        }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Lectern/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        let (data, response) = try await fetchData(request)
        if response.statusCode == 404 {
            // No published releases yet.
            return nil
        }
        guard response.statusCode == 200 else {
            throw AppUpdateError.network
        }
        return try GitHubReleaseParser.parseLatest(data: data, currentVersion: currentVersion)
    }

    @MainActor
    func install(_ release: AvailableRelease) async throws {
        let targetApp = Bundle.main.bundleURL
        guard targetApp.pathExtension == "app",
              FileManager.default.isWritableFile(atPath: targetApp.deletingLastPathComponent().path) else {
            NSWorkspace.shared.open(release.releaseURL)
            throw AppUpdateError.notInstallable
        }
        guard let checksumsURL = release.checksumsURL else {
            NSWorkspace.shared.open(release.releaseURL)
            throw AppUpdateError.missingChecksum
        }

        let expectedBundleID = Bundle.main.bundleIdentifier
        let staging = try await Task.detached(priority: .userInitiated) { () throws -> (folder: URL, app: URL) in
            let folder = FileManager.default.temporaryDirectory
                .appending(path: "lectern-update-\(UUID().uuidString)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            do {
                let checksumsRequest = URLRequest(url: checksumsURL)
                let (checksumsData, checksumsResponse) = try await fetchData(checksumsRequest)
                guard checksumsResponse.statusCode == 200,
                      let checksumsText = String(data: checksumsData, encoding: .utf8),
                      let expectedHash = SHA256Checksum.expectedDigest(in: checksumsText, forFile: release.zipName) else {
                    throw AppUpdateError.missingChecksum
                }

                let downloadedZip = try await downloadFile(from: release.zipURL, into: folder.appending(path: release.zipName))
                let actualHash = try SHA256Checksum.digest(of: downloadedZip)
                guard actualHash == expectedHash else {
                    throw AppUpdateError.checksumMismatch
                }

                let unpacked = folder.appending(path: "unpacked", directoryHint: .isDirectory)
                try FileManager.default.createDirectory(at: unpacked, withIntermediateDirectories: true)
                try runDittoExtract(zip: downloadedZip, into: unpacked)

                let extractedApp = unpacked.appending(path: "Lectern.app", directoryHint: .isDirectory)
                let executable = extractedApp.appending(path: "Contents/MacOS/Lectern")
                guard FileManager.default.isExecutableFile(atPath: executable.path) else {
                    throw AppUpdateError.invalidArchive
                }
                if let expectedBundleID,
                   let newBundleID = Bundle(url: extractedApp)?.bundleIdentifier,
                   newBundleID != expectedBundleID {
                    throw AppUpdateError.invalidArchive
                }
                return (folder, extractedApp)
            } catch {
                try? FileManager.default.removeItem(at: folder)
                throw error
            }
        }.value

        try launchReplacementHelper(
            stagingFolder: staging.folder,
            newApp: staging.app,
            targetApp: targetApp,
            currentPID: ProcessInfo.processInfo.processIdentifier
        )
        NSApp.terminate(nil)
    }

    private func fetchData(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let session = Self.ephemeralSession()
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw AppUpdateError.unreadableRelease }
            return (data, http)
        } catch let error as AppUpdateError {
            throw error
        } catch {
            throw AppUpdateError.network
        }
    }

    private func downloadFile(from url: URL, into destination: URL) async throws -> URL {
        let session = Self.ephemeralSession()
        do {
            let (tempFile, response) = try await session.download(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw AppUpdateError.network
            }
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: tempFile, to: destination)
            return destination
        } catch let error as AppUpdateError {
            throw error
        } catch {
            throw AppUpdateError.network
        }
    }

    private static func ephemeralSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.urlCache = nil
        return URLSession(configuration: config)
    }

    private func runDittoExtract(zip: URL, into directory: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", zip.path, directory.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw AppUpdateError.invalidArchive
        }
    }

    /// Spawns a detached shell helper that waits for this process to exit, atomically swaps the `.app` bundle, clears quarantine, and relaunches.
    private func launchReplacementHelper(
        stagingFolder: URL,
        newApp: URL,
        targetApp: URL,
        currentPID: Int32
    ) throws {
        let script = """
        #!/bin/zsh
        set -euo pipefail
        PID="$1"
        NEW_APP="$2"
        TARGET_APP="$3"
        STAGING="$4"
        BACKUP="${TARGET_APP}.previous-$$"

        for _ in {1..150}; do
          kill -0 "$PID" 2>/dev/null || break
          sleep 0.1
        done

        if [[ -d "$TARGET_APP" ]]; then
          mv "$TARGET_APP" "$BACKUP"
        fi

        if mv "$NEW_APP" "$TARGET_APP"; then
          rm -rf "$BACKUP"
          xattr -dr com.apple.quarantine "$TARGET_APP" 2>/dev/null || true
          open "$TARGET_APP"
        else
          if [[ -d "$BACKUP" ]]; then
            mv "$BACKUP" "$TARGET_APP"
          fi
        fi
        rm -rf "$STAGING"
        """
        let scriptFile = stagingFolder.appending(path: "apply-update.zsh")
        try script.write(to: scriptFile, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptFile.path)

        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/zsh")
        helper.arguments = [scriptFile.path, String(currentPID), newApp.path, targetApp.path, stagingFolder.path]
        helper.standardInput = FileHandle.nullDevice
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        try helper.run()
    }
}
