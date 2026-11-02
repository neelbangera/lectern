import Testing
@testable import LecternApp

@Suite("AppBanner publish failure")
struct PublishFailureBannerTests {
    @Test("A failed publish shows the publish banner")
    func failedPublishShowsBanner() {
        let shown = AppBanner.current(
            developmentPath: nil,
            failure: nil,
            publishFailed: true,
            courses: [],
            offered: OfferedSections(),
            umichSignedIn: true,
            googleSignedIn: true
        )
        #expect(shown == [.publishFailed])
    }

    @Test("No publish banner when the last publish did not fail")
    func noBannerWithoutFailure() {
        let shown = AppBanner.current(
            developmentPath: nil,
            failure: nil,
            publishFailed: false,
            courses: [],
            offered: OfferedSections(),
            umichSignedIn: true,
            googleSignedIn: true
        )
        #expect(shown.isEmpty)
    }

    @Test("The publish banner comes after the failure banner and before the sign-in banner")
    func orderAfterFailureBeforeSignIn() {
        let shown = AppBanner.current(
            developmentPath: nil,
            failure: "Could not save the course.",
            publishFailed: true,
            courses: [fakeCourse()],
            offered: OfferedSections(),
            umichSignedIn: false,
            googleSignedIn: true
        )
        #expect(shown == [.failure("Could not save the course."), .publishFailed, .umichSignInExpired])
    }

    @Test("The publish banner comes before the new-section banner")
    func orderBeforeNewSections() {
        let course = fakeCourse(sections: [fakeDiscussion("001"), fakeDiscussion("002")])
        let shown = AppBanner.current(
            developmentPath: nil,
            failure: nil,
            publishFailed: true,
            courses: [course],
            offered: offeredRecord(courseID: 1, numbers: ["001"]),
            umichSignedIn: true,
            googleSignedIn: true
        )
        #expect(shown == [
            .publishFailed,
            .newSections(courseID: 1, code: "FAKE 101", sections: [fakeDiscussion("002")]),
        ])
    }

    @Test("The publish banner says the last publish failed and that the next success clears it")
    func messageText() {
        #expect(AppBanner.publishFailed.message == "The last publish failed. This banner clears after the next successful publish.")
    }
}
