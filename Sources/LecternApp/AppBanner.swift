import LecternCore
import SwiftUI

/// Notices shown above the window's content, most urgent first.
enum AppBanner: Hashable {
    /// A development run, with sample courses and stub sign-ins, using the database at `path`.
    case development(path: String)
    /// The last action failed with this message.
    case failure(String)
    /// Courses are followed, but the UMich session is gone.
    case umichSignInExpired
    /// Slide folders are chosen, but Google isn't signed in to read them.
    case googleSignInNeeded

    /// The banners for the current state.
    static func current(
        developmentPath: String?,
        failure: String?,
        courses: [Course],
        umichSignedIn: Bool,
        googleSignedIn: Bool
    ) -> [AppBanner] {
        var banners: [AppBanner] = []
        if let developmentPath {
            banners.append(.development(path: developmentPath))
        }
        if let failure {
            banners.append(.failure(failure))
        }
        let followed = courses.filter(\.isFollowed)
        if !followed.isEmpty, !umichSignedIn {
            banners.append(.umichSignInExpired)
        }
        if followed.contains(where: { $0.slideFolderID != nil }), !googleSignedIn {
            banners.append(.googleSignInNeeded)
        }
        return banners
    }
}

/// One banner with the action that fixes it.
struct BannerView: View {
    @Environment(AppModel.self) private var app
    let banner: AppBanner

    var body: some View {
        HStack(spacing: 8) {
            Text(message)
            Spacer()
            switch banner {
            case .failure:
                Button("Dismiss") { app.dismissFailure() }
            case .umichSignInExpired, .googleSignInNeeded:
                SettingsLink { Text("Open Settings") }
            case .development:
                EmptyView()
            }
        }
        .font(.callout)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.12))
    }

    /// The text of the banner.
    private var message: String {
        switch banner {
        case .development(let path):
            "Development run: sample courses and stub sign-ins. Database: \(path)"
        case .failure(let text):
            text
        case .umichSignInExpired:
            "Your UMich sign-in has expired. Sign in again in Settings."
        case .googleSignInNeeded:
            "Google Drive needs you to sign in again to read slides."
        }
    }
}
