import LecternCore
import Testing
@testable import LecternApp

@Suite("AppBanner")
struct AppBannerTests {
    @Test("A development run shows the development banner with the database path")
    func developmentBannerShowsForDevelopmentRuns() {
        let banners = AppBanner.current(
            developmentPath: "fake-dev/lectern.sqlite",
            failure: nil,
            publishFailed: false,
            courses: [],
            offered: OfferedSections(),
            umichSignedIn: true,
            googleSignedIn: true
        )
        #expect(banners == [.development(path: "fake-dev/lectern.sqlite")])
    }
}

@Suite("AppBanner new sections")
struct NewSectionBannerTests {
    @Test("A discussion section that was never offered shows the new-section banner")
    func unofferedSectionShowsBanner() {
        let course = fakeCourse(sections: [fakeDiscussion("001"), fakeDiscussion("002")])
        let shown = currentBanners(courses: [course], offered: offeredRecord(courseID: 1, numbers: ["001"]))
        #expect(shown == [.newSections(courseID: 1, code: "FAKE 101", sections: [fakeDiscussion("002")])])
    }

    @Test("A course with no offered record shows no banner, because nothing in it can count as new yet")
    func courseWithoutRecordShowsNoBanner() {
        let course = fakeCourse(sections: [fakeDiscussion("001")])
        #expect(currentBanners(courses: [course], offered: OfferedSections()).isEmpty)
    }

    @Test("Every discussion section already offered shows no banner")
    func allOfferedShowsNoBanner() {
        let course = fakeCourse(sections: [fakeDiscussion("001"), fakeDiscussion("002")])
        let shown = currentBanners(courses: [course], offered: offeredRecord(courseID: 1, numbers: ["001", "002"]))
        #expect(shown.isEmpty)
    }

    @Test("A new lecture section shows no banner, because only discussion sections are offered")
    func newLectureShowsNoBanner() {
        let course = fakeCourse(sections: [fakeLecture("L01"), fakeDiscussion("001")])
        let shown = currentBanners(courses: [course], offered: offeredRecord(courseID: 1, numbers: ["001"]))
        #expect(shown.isEmpty)
    }

    @Test("An unfollowed course shows no new-section banner")
    func unfollowedCourseShowsNoBanner() {
        let course = fakeCourse(isFollowed: false, sections: [fakeDiscussion("001"), fakeDiscussion("002")])
        let shown = currentBanners(courses: [course], offered: offeredRecord(courseID: 1, numbers: ["001"]))
        #expect(shown.isEmpty)
    }

    @Test("The banner names the course and the new section, and asks the owner to choose or dismiss")
    func bannerTextNamesTheSection() {
        let banner = AppBanner.newSections(courseID: 1, code: "FAKE 101", sections: [fakeDiscussion("002")])
        #expect(banner.message == "FAKE 101 has a new discussion section: 002. Choose one in Settings or dismiss this.")
    }

    @Test("Several new sections are listed together")
    func severalNewSectionsAreListed() {
        let banner = AppBanner.newSections(
            courseID: 1,
            code: "FAKE 101",
            sections: [fakeDiscussion("002"), fakeDiscussion("003")]
        )
        #expect(banner.message == "FAKE 101 has new discussion sections: 002, 003. Choose one in Settings or dismiss this.")
    }

    @Test("A sign-in banner comes before the new-section banner")
    func newSectionsComeAfterSignIn() {
        let course = fakeCourse(sections: [fakeDiscussion("001"), fakeDiscussion("002")])
        let shown = AppBanner.current(
            developmentPath: nil,
            failure: nil,
            publishFailed: false,
            courses: [course],
            offered: offeredRecord(courseID: 1, numbers: ["001"]),
            umichSignedIn: false,
            googleSignedIn: true
        )
        #expect(shown == [
            .umichSignInExpired,
            .newSections(courseID: 1, code: "FAKE 101", sections: [fakeDiscussion("002")]),
        ])
    }
}

/// The banners for the given courses and offered record, with the development run and sign-ins left out.
private func currentBanners(courses: [Course], offered: OfferedSections) -> [AppBanner] {
    AppBanner.current(
        developmentPath: nil,
        failure: nil,
        publishFailed: false,
        courses: courses,
        offered: offered,
        umichSignedIn: true,
        googleSignedIn: true
    )
}
