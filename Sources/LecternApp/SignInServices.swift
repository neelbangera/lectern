import Foundation
import LecternCore

/// The owner's UMich session, which Canvas and Leccap share. The real sign-in window arrives with T-16.
@MainActor
protocol UMichSession: AnyObject {
    /// Whether a session is held now.
    var isSignedIn: Bool { get }
    /// Signs in, showing the sign-in window if needed. Throws when sign-in fails or is cancelled.
    func signIn() async throws
    /// Forgets the session.
    func signOut()
}

/// The owner's Google sign-in for reading slide folders. The real sign-in arrives with T-20.
@MainActor
protocol GoogleDriveSession: AnyObject {
    /// Whether a sign-in is held now.
    var isSignedIn: Bool { get }
    /// Signs in with Google. Throws when sign-in fails or is cancelled.
    func signIn() async throws
    /// Forgets the sign-in.
    func signOut()
    /// Folders the owner can pick a course's slide deck folder from. Throws when signed out.
    func folders() async throws -> [SlideFolder]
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

/// The UMich session used by real runs until T-16 exists. It is never signed in.
@MainActor
final class UnavailableUMichSession: UMichSession {
    var isSignedIn: Bool { false }

    func signIn() async throws { throw ServiceError.notBuilt("UMich sign-in") }

    func signOut() {}
}

/// The Google session used by real runs until T-20 exists. It is never signed in.
@MainActor
final class UnavailableGoogleDriveSession: GoogleDriveSession {
    var isSignedIn: Bool { false }

    func signIn() async throws { throw ServiceError.notBuilt("Google sign-in") }

    func signOut() {}

    func folders() async throws -> [SlideFolder] { throw ServiceError.signedOut("Google Drive") }
}

/// The catalog used by real runs until T-17 exists. It finds nothing and says so.
struct UnavailableLectureCatalog: LectureCatalog {
    func discover() async throws -> [CatalogCourse] { throw ServiceError.notBuilt("Course discovery") }
}
