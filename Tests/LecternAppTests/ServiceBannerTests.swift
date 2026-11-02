import Testing
@testable import LecternApp

@Suite("AppBanner tools, jobs, and sessions")
struct ServiceBannerTests {
    @Test("A missing required tool shows the tool banner")
    func missingRequiredToolShowsBanner() {
        #expect(currentServiceBanners(missingRequiredTools: ["git"]) == [.toolMissing])
    }

    @Test("No tool banner when every required tool was found")
    func noToolBannerWhenFound() {
        #expect(currentServiceBanners(missingRequiredTools: []).isEmpty)
    }

    @Test("A job that failed on every try shows the job banner")
    func failedJobShowsBanner() {
        #expect(currentServiceBanners(jobFailed: true) == [.jobFailed])
    }

    @Test("An expired sign-in shows the session banner")
    func expiredSignInShowsBanner() {
        #expect(currentServiceBanners(expiredSignIns: [.google]) == [.sessionExpired])
    }

    @Test("Several expired sign-ins still show one session banner")
    func severalExpiredSignInsShowOneBanner() {
        #expect(currentServiceBanners(expiredSignIns: [.umich, .google]) == [.sessionExpired])
    }

    @Test("The new banners come after the failure and before the sign-in banners, in the order tool, publish, job, session")
    func orderBeforeSignIn() {
        let shown = AppBanner.current(
            developmentPath: nil,
            failure: "Could not save the course.",
            publishFailed: true,
            courses: [fakeCourse()],
            offered: OfferedSections(),
            umichSignedIn: false,
            googleSignedIn: true,
            missingRequiredTools: ["ffmpeg"],
            jobFailed: true,
            expiredSignIns: [.google]
        )
        #expect(shown == [
            .failure("Could not save the course."),
            .toolMissing,
            .publishFailed,
            .jobFailed,
            .sessionExpired,
            .umichSignInExpired,
        ])
    }

    @Test("The tool banner names the required tools and asks for a restart")
    func toolMessage() {
        #expect(AppBanner.toolMissing.message == "A tool Lectern needs is missing: ffmpeg, uv, or git. Install it, then restart Lectern.")
    }

    @Test("The job and session banners have fixed text")
    func jobAndSessionMessages() {
        #expect(AppBanner.jobFailed.message == "A background task failed repeatedly and has stopped. Dismiss this to hide it.")
        #expect(AppBanner.sessionExpired.message == "A sign-in has expired. Sign in again in Settings.")
    }

    @Test("No new banner shows a URL, a token, a cookie, or a file path", arguments: ["http", "token", "cookie", "/"])
    func newBannersShowNoRawText(_ leak: String) {
        for banner in [AppBanner.toolMissing, .jobFailed, .sessionExpired] {
            #expect(!banner.message.contains(leak))
        }
    }
}

/// The banners for the new states, with the development run, sign-ins, and courses left out.
private func currentServiceBanners(
    missingRequiredTools: [String] = [],
    jobFailed: Bool = false,
    expiredSignIns: Set<SignInService> = []
) -> [AppBanner] {
    AppBanner.current(
        developmentPath: nil,
        failure: nil,
        publishFailed: false,
        courses: [],
        offered: OfferedSections(),
        umichSignedIn: true,
        googleSignedIn: true,
        missingRequiredTools: missingRequiredTools,
        jobFailed: jobFailed,
        expiredSignIns: expiredSignIns
    )
}
