import AppKit
import Foundation
import LecternCore
import LecternLeccap
import LecternSlides

/// The owner's UMich session, which Canvas and Leccap share.
@MainActor
protocol UMichSession: AnyObject {
    /// Whether a session is held now.
    var isSignedIn: Bool { get }
    /// Signs in, showing the sign-in window if needed. Throws when sign-in fails or is cancelled.
    func signIn() async throws
    /// Forgets the session.
    func signOut()
    /// Tries to get a working session again without showing a window. Returns whether it worked.
    func renewWithoutWindow() async -> Bool
    /// Waits for a browser on this Mac to sign in to UMich again and takes that sign-in. Returns whether it renewed, or false once cancelled.
    func renewWhenBrowserSignsIn() async -> Bool
}

extension UMichSession {
    func renewWithoutWindow() async -> Bool { false }
    func renewWhenBrowserSignsIn() async -> Bool { false }
}

/// The user's Google sign-in for reading slide folders.
@MainActor
protocol GoogleDriveSession: AnyObject {
    /// Whether a sign-in is held now.
    var isSignedIn: Bool { get }
    /// Whether a Google OAuth client ID is configured (from the bundle or Application Support).
    var isConfigured: Bool { get }
    /// The configured Google OAuth client ID, if any.
    var configuredClientID: String? { get }
    /// Saves or clears a runtime Google OAuth client ID outside the app bundle.
    func setClientID(_ clientID: String?) async throws
    /// Signs in with Google. Throws when sign-in fails or is cancelled.
    func signIn() async throws
    /// Forgets the sign-in.
    func signOut()
    /// Folders the user can pick a course's slide deck folder from. Throws when signed out.
    func folders() async throws -> [SlideFolder]
}

extension GoogleDriveSession {
    var isConfigured: Bool { true }
    var configuredClientID: String? { nil }
    func setClientID(_ clientID: String?) async throws {}
}

/// Courses and recordings the owner can follow, as Canvas and Leccap list them. Real discovery arrives with T-17.
protocol LectureCatalog: Sendable {
    /// Every course with lecture recordings, each with all of its recordings. Throws when discovery fails.
    func discover() async throws -> [CatalogCourse]
}

/// A Google Drive folder that holds a course's slide decks.
struct SlideFolder: Hashable, Identifiable, Sendable {
    /// Drive folder id.
    let id: String
    /// Folder name as Drive shows it.
    let name: String
}

/// One course from discovery, with every recording found for it.
struct CatalogCourse: Sendable {
    /// The course, with its catalog fields. Its sections are filled in from `recordings`.
    var course: Course
    /// Every recording Leccap lists for the course.
    var recordings: [Recording]
}

/// Errors from the sign-in and discovery services.
enum ServiceError: LocalizedError {
    /// The service exists in the plan but its code hasn't been written yet.
    case notBuilt(String)
    /// The service needs a sign-in first.
    case signedOut(String)

    var errorDescription: String? {
        switch self {
        case .notBuilt(let feature): "\(feature) isn't built yet."
        case .signedOut(let service): "Sign in to \(service) first."
        }
    }
}

extension UMichWebSession: UMichSession {}

/// The real Google sign-in. Reads an optional user override from `~/Library/Application Support/Lectern/config/google-oauth.json`, falling back to the built-in `GoogleClientID` in `Info.plist`.
@MainActor
final class GoogleWebSession: GoogleDriveSession {
    private(set) var isSignedIn: Bool
    private(set) var configuredClientID: String?
    private let authorizer: GoogleAuthorizer
    private let configFile: GoogleClientConfigFile
    /// The Drive client for this sign-in.
    let drive: GoogleDriveClient

    var isConfigured: Bool { configuredClientID != nil }

    init(configFile: GoogleClientConfigFile = GoogleClientConfigFile()) {
        self.configFile = configFile
        let store = GoogleTokenFile()
        let transport = URLSessionGoogleTransport()
        let bundledID = (Bundle.main.object(forInfoDictionaryKey: "GoogleClientID") as? String)
            .flatMap { GoogleOAuthClient(clientID: $0)?.clientID }
        let clientID = configFile.loadClientID() ?? bundledID
        configuredClientID = clientID
        authorizer = GoogleAuthorizer(
            client: clientID.flatMap(GoogleOAuthClient.init(clientID:)),
            store: store,
            transport: transport,
            web: WebAuthenticationSignIn()
        )
        drive = GoogleDriveClient(authorizer: authorizer, transport: transport)
        isSignedIn = store.load() != nil
    }

    func setClientID(_ clientID: String?) async throws {
        let trimmed = clientID?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = (trimmed?.isEmpty ?? true) ? nil : trimmed
        if let normalized, GoogleOAuthClient(clientID: normalized) == nil {
            throw GoogleError.notConfigured
        }
        try configFile.saveClientID(normalized)
        let bundledID = (Bundle.main.object(forInfoDictionaryKey: "GoogleClientID") as? String)
            .flatMap { GoogleOAuthClient(clientID: $0)?.clientID }
        let effective = normalized ?? bundledID
        configuredClientID = effective
        await authorizer.setClient(effective.flatMap(GoogleOAuthClient.init(clientID:)))
    }

    func signIn() async throws {
        try await authorizer.signIn()
        isSignedIn = true
    }

    func signOut() {
        isSignedIn = false
        Task { await authorizer.signOut() }
    }

    func folders() async throws -> [SlideFolder] {
        guard isSignedIn else { throw ServiceError.signedOut("Google Drive") }
        do {
            return try await drive.folders().map { SlideFolder(id: $0.id, name: $0.name) }
        } catch GoogleError.signInNeeded {
            isSignedIn = false
            throw GoogleError.signInNeeded
        }
    }

    /// When the saved sign-in happened and how long Google said it lasts, for the 7-day check.
    var signInRecord: (signedInAt: Date, refreshTokenLifetime: TimeInterval?)? {
        get async { await authorizer.signInRecord }
    }
}

#if DEBUG
/// The dev action for T-20: with `LECTERN_DEV_DRIVE_CHECK` set to a folder link, folder id, or part of a folder name, signs in if needed, writes the folder's files, and those of its subfolders, to standard error, and quits.
@MainActor
enum DevelopmentDriveCheck {
    private static let variable = "LECTERN_DEV_DRIVE_CHECK"

    /// Starts the check on a real session when the variable is set.
    static func startIfRequested(session: any GoogleDriveSession) {
        guard let target = ProcessInfo.processInfo.environment[variable], !target.isEmpty,
              let session = session as? GoogleWebSession else { return }
        Task {
            // Gives the first window time to appear, so the sign-in has one to attach to.
            try? await Task.sleep(for: .seconds(1))
            await run(target: target, session: session)
            NSApp.terminate(nil)
        }
    }

    private static func run(target: String, session: GoogleWebSession) async {
        do {
            log("Signed in at launch: \(session.isSignedIn)")
            if let record = await session.signInRecord {
                let days = Date().timeIntervalSince(record.signedInAt) / 86_400
                let lifetime = record.refreshTokenLifetime.map { "\(Int($0 / 3_600)) hours" } ?? "not stated"
                log(String(format: "Saved sign-in is %.2f days old; refresh token lifetime: %@", days, lifetime))
            }
            if !session.isSignedIn {
                try await session.signIn()
                log("Signed in")
            }
            for folder in try await matchingFolders(target, session: session) {
                let files = try await session.drive.listFiles(inFolder: folder.id)
                log("Folder \"\(folder.name)\": \(files.count) items")
                for file in files {
                    log("  \(file.name) [\(file.mimeType)] \(file.modifiedTime.formatted(.iso8601))")
                    if file.mimeType == "application/vnd.google-apps.folder" {
                        for child in try await session.drive.listFiles(inFolder: file.id) {
                            log("    \(child.name) [\(child.mimeType)] \(child.modifiedTime.formatted(.iso8601))")
                        }
                    }
                }
            }
        } catch {
            log("Drive check stopped: \(error.localizedDescription)")
        }
    }

    /// The folder a link or id names, or else the folders whose names contain `target`.
    private static func matchingFolders(_ target: String, session: GoogleWebSession) async throws -> [DriveFile] {
        if let id = folderID(in: target) {
            return [try await session.drive.metadata(fileID: id)]
        }
        let matches = try await session.drive.folders().filter { $0.name.localizedCaseInsensitiveContains(target) }
        log("\(matches.count) folders match")
        return matches
    }

    /// The id in a `drive.google.com/.../folders/<id>` link, or `target` itself if it has the shape of an id.
    private static func folderID(in target: String) -> String? {
        if let path = URL(string: target)?.pathComponents, let index = path.firstIndex(of: "folders"), index + 1 < path.count {
            return path[index + 1]
        }
        return target.count >= 25 && !target.contains(" ") ? target : nil
    }

    private static func log(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }
}
#endif

/// The catalog used by real runs until T-17 exists. It finds nothing and says so.
struct UnavailableLectureCatalog: LectureCatalog {
    func discover() async throws -> [CatalogCourse] { throw ServiceError.notBuilt("Course discovery") }
}
