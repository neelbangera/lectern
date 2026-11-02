import LecternCore
import SwiftUI

/// Notices shown above the window's content, most urgent first.
enum AppBanner: Hashable {
    /// A development run, with sample courses and stub sign-ins, using the database at `path`.
    case development(path: String)
    /// The last action failed with this message.
    case failure(String)
    /// The last publish failed. It clears after the next successful publish.
    case publishFailed
    /// Courses are followed, but the UMich session is gone.
    case umichSignInExpired
    /// Slide folders are chosen, but Google isn't signed in to read them.
    case googleSignInNeeded
    /// A followed course has discussion sections the owner was never offered, such as one posted after the last choice.
    case newSections(courseID: Int, code: String, sections: [CourseSection])

    /// The banners for the current state.
    static func current(
        developmentPath: String?,
        failure: String?,
        publishFailed: Bool,
        courses: [Course],
        offered: OfferedSections,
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
        if publishFailed {
            banners.append(.publishFailed)
        }
        let followed = courses.filter(\.isFollowed)
        if !followed.isEmpty, !umichSignedIn {
            banners.append(.umichSignInExpired)
        }
        if followed.contains(where: { $0.slideFolderID != nil }), !googleSignedIn {
            banners.append(.googleSignInNeeded)
        }
        for course in followed {
            // A course with no record yet has nothing to compare against, so nothing in it counts as new.
            guard let numbers = offered.numbers(courseID: course.id) else { continue }
            let fresh = SectionRules.newSections(
                course.sections,
                offered: numbers.map { CourseSection(number: $0) }
            )
            if !fresh.isEmpty {
                banners.append(.newSections(courseID: course.id, code: course.code, sections: fresh))
            }
        }
        return banners
    }

    /// The text of the banner.
    var message: String {
        switch self {
        case .development(let path):
            "Development run: sample courses and stub sign-ins. Database: \(path)"
        case .failure(let text):
            text
        case .publishFailed:
            "The last publish failed. This banner clears after the next successful publish."
        case .umichSignInExpired:
            "Your UMich sign-in has expired. Sign in again in Settings."
        case .googleSignInNeeded:
            "Google Drive needs you to sign in again to read slides."
        case .newSections(_, let code, let sections):
            Self.newSectionsText(code: code, sections: sections)
        }
    }

    /// The new-section text, such as `FAKE 101 has a new discussion section: 002. Choose one in Settings or dismiss this.`
    private static func newSectionsText(code: String, sections: [CourseSection]) -> String {
        let noun = sections.count == 1 ? "a new discussion section" : "new discussion sections"
        let labels = sections.map { SectionChoices.label(for: $0) }.joined(separator: ", ")
        return "\(code) has \(noun): \(labels). Choose one in Settings or dismiss this."
    }
}

/// One banner with the action that fixes it.
struct BannerView: View {
    @Environment(AppModel.self) private var app
    let banner: AppBanner

    var body: some View {
        HStack(spacing: 8) {
            Text(banner.message)
            Spacer()
            actions
        }
        .font(.callout)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.12))
    }

    /// The controls that fix the banner, if it has any.
    @ViewBuilder
    private var actions: some View {
        switch banner {
        case .failure:
            Button("Dismiss") { app.dismissFailure() }
        case .umichSignInExpired, .googleSignInNeeded:
            SettingsLink { Text("Open Settings") }
        case .newSections(let courseID, _, _):
            SettingsLink { Text("Open Settings") }
            Button("Dismiss") { app.dismissNewSections(courseID: courseID) }
        case .development, .publishFailed:
            EmptyView()
        }
    }
}
