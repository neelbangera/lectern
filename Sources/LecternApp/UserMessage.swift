import Foundation
import LecternLeccap
import LecternLibrary
import LecternQuiz
import LecternSlides

/// The text a banner or form shows for an error. Errors Lectern wrote with fixed text keep it; anything else, such as a system or git error that could carry a path, URL, or token, gets a fixed message instead.
enum UserMessage {
    /// Fixed text for `error`.
    static func text(for error: any Error) -> String {
        switch error {
        case let error as ServiceError:
            return error.errorDescription ?? generic
        case let error as LibrarySettingsError:
            return error.errorDescription ?? generic
        case let error as UMichSignInError:
            return error.errorDescription ?? generic
        case let error as GoogleError:
            return error.errorDescription ?? generic
        case let error as ClaudeError:
            return error.errorDescription ?? generic
        case let error as AppUpdateError:
            return error.errorDescription ?? generic
        case let error as LeccapDiscoveryError:
            return text(for: error)
        case let error as MigrationError:
            return text(for: error)
        default:
            return generic
        }
    }

    /// Shown for errors whose own text could carry something private.
    static let generic = "Something went wrong. Try again."

    private static func text(for error: LeccapDiscoveryError) -> String {
        switch error {
        case .sessionExpired: "Your UMich sign-in has expired. Sign in again in Settings."
        case .requestFailed: "Canvas or Leccap didn't answer. Try again later."
        case .unexpectedResponse(step: "product"): "Leccap is probably still processing this recording. Try again in an hour or so."
        case .unexpectedResponse: "Canvas or Leccap sent a page Lectern can't read."
        case .storageFailed: "Lectern couldn't save to its library."
        }
    }

    private static func text(for error: MigrationError) -> String {
        switch error {
        case .missingSource: "The lecture-transcripts folder wasn't found."
        case .alreadyExists: "The library folder already has files the import would write. Import into an empty checkout."
        }
    }
}
