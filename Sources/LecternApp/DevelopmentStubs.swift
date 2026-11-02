#if DEBUG
import Foundation

/// A UMich session stand-in for development runs. It makes no network calls and keeps its state in memory.
@MainActor
final class StubUMichSession: UMichSession {
    private(set) var isSignedIn: Bool

    /// Starts signed in or out.
    init(signedIn: Bool) {
        isSignedIn = signedIn
    }

    func signIn() async throws {
        isSignedIn = true
    }

    func signOut() {
        isSignedIn = false
    }
}

/// A Google sign-in stand-in for development runs. It lists two fake folders and makes no network calls.
@MainActor
final class StubGoogleDriveSession: GoogleDriveSession {
    private(set) var isSignedIn: Bool

    /// Starts signed in or out.
    init(signedIn: Bool) {
        isSignedIn = signedIn
    }

    func signIn() async throws {
        isSignedIn = true
    }

    func signOut() {
        isSignedIn = false
    }

    func folders() async throws -> [SlideFolder] {
        guard isSignedIn else { throw ServiceError.signedOut("Google Drive") }
        return [
            SlideFolder(id: "sample-folder-101", name: "Sample slides · FAKE 101"),
            SlideFolder(id: "sample-folder-202", name: "Sample slides · FAKE 202"),
        ]
    }
}
#endif
