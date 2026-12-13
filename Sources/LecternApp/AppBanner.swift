import LecternCore
import SwiftUI

/// Notices shown above the window's content, most urgent first.
enum AppBanner: Hashable {
    /// A development run, with sample courses and stub sign-ins, using the database at `path`.
    case development(path: String)
    /// The last action failed with this message.
    case failure(String)
    /// A tool Lectern needs at launch wasn't found. Optional tools, such as LibreOffice, never show this.
    case toolMissing
    /// The last publish failed. It clears after the next successful publish.
    case publishFailed
    /// A background job failed on every try and stopped. The owner dismisses it.
    case jobFailed
    /// A sign-in stopped working while the app was running, so the owner has to sign in again.
    case sessionExpired
    /// Courses are followed, but the UMich session is gone.
    case umichSignInExpired
    /// Slide folders are chosen, but Google isn't signed in to read them.
    case googleSignInNeeded
    /// A course's last slide sync left decks whose names need a check, or files that didn't sync. It clears after a clean sync.
    case slideReview(SlideReview)
    /// A followed course has discussion sections the owner was never offered, such as one posted after the last choice.
    case newSections(courseID: Int, code: String, sections: [CourseSection])
    /// A newer version of Lectern is available on GitHub Releases.
    case updateAvailable(AvailableRelease)

    /// The banners for the current state.
    static func current(
        developmentPath: String?,
        failure: String?,
        publishFailed: Bool,
        courses: [Course],
        offered: OfferedSections,
        umichSignedIn: Bool,
        googleSignedIn: Bool,
        missingRequiredTools: [String] = [],
        jobFailed: Bool = false,
        expiredSignIns: Set<SignInService> = [],
        slideReviews: [SlideReview] = [],
        availableUpdate: AvailableRelease? = nil
    ) -> [AppBanner] {
        var banners: [AppBanner] = []
        if let developmentPath {
            banners.append(.development(path: developmentPath))
        }
        if let failure {
            banners.append(.failure(failure))
        }
        if let availableUpdate {
            banners.append(.updateAvailable(availableUpdate))
        }
        if !missingRequiredTools.isEmpty {
            banners.append(.toolMissing)
        }
        if publishFailed {
            banners.append(.publishFailed)
        }
        if jobFailed {
            banners.append(.jobFailed)
        }
        if !expiredSignIns.isEmpty {
            banners.append(.sessionExpired)
        }
        let followed = courses.filter(\.isFollowed)
        if !followed.isEmpty, !umichSignedIn {
            banners.append(.umichSignInExpired)
        }
        if followed.contains(where: { $0.slideFolderID != nil }), !googleSignedIn {
            banners.append(.googleSignInNeeded)
        }
        // A review for a course the owner has unfollowed is left behind, since no sync clears it.
        for review in slideReviews where !review.isEmpty && followed.contains(where: { $0.id == review.courseID }) {
            banners.append(.slideReview(review))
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
        case .toolMissing:
            "A tool Lectern needs is missing: ffmpeg, uv, or git. Install it, then restart Lectern."
        case .publishFailed:
            "The last publish failed. This banner clears after the next successful publish."
        case .jobFailed:
            "A background task failed repeatedly and has stopped. Dismiss this to hide it."
        case .sessionExpired:
            "A sign-in has expired. Sign in again in Settings."
        case .umichSignInExpired:
            "Your UMich sign-in has expired. Sign in again in Settings."
        case .googleSignInNeeded:
            "Google Drive needs you to sign in again to read slides."
        case .slideReview(let review):
            Self.slideReviewText(review)
        case .newSections(_, let code, let sections):
            Self.newSectionsText(code: code, sections: sections)
        case .updateAvailable(let release):
            "Lectern \(release.version) is available."
        }
    }

    /// The slide-review text, such as `FAKE 101 slides need a name check: 05-er.pdf. Check their names in Drive.`
    private static func slideReviewText(_ review: SlideReview) -> String {
        var sentences: [String] = []
        if !review.needsReview.isEmpty {
            sentences.append("\(review.code) slides need a name check: \(review.needsReview.joined(separator: ", ")). Check their names in Drive.")
        }
        if !review.issues.isEmpty {
            sentences.append("\(review.code) slide files didn't sync and will be retried: \(review.issues.joined(separator: "; ")).")
        }
        return sentences.joined(separator: " ")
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
        case .jobFailed:
            Button("Dismiss") { app.dismissJobFailure() }
        case .sessionExpired, .umichSignInExpired, .googleSignInNeeded:
            SettingsLink { Text("Open Settings") }
        case .newSections(let courseID, _, _):
            SettingsLink { Text("Open Settings") }
            Button("Dismiss") { app.dismissNewSections(courseID: courseID) }
        case .updateAvailable(let release):
            if app.isInstallingUpdate {
                ProgressView().controlSize(.small)
                Text("Updating…").foregroundStyle(.secondary)
            } else {
                Link("Release Notes", destination: release.releaseURL)
                Button("Update") { Task { await app.installAvailableUpdate() } }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button("Later") { app.dismissAvailableUpdate() }
            }
        case .development, .toolMissing, .publishFailed, .slideReview:
            EmptyView()
        }
    }
}
