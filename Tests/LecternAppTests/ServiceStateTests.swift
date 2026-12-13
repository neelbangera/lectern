import Testing
@testable import LecternApp

@Suite("Service state")
@MainActor
struct ServiceStateTests {
    @Test("An expired sign-in the app counts as signed in shows the session banner")
    func expiryWhileSignedInShowsBanner() {
        let (model, defaults) = makeTestModel(umichSignedIn: true)
        defer { defaults.remove() }
        model.serviceReported(.sessionExpired(.umich))
        #expect(model.banners == [.sessionExpired])
    }

    @Test("An expired sign-in the app counts as signed out is ignored, because the sign-in banner covers that case")
    func expiryWhileSignedOutIsIgnored() {
        let (model, defaults) = makeTestModel(umichSignedIn: false)
        defer { defaults.remove() }
        model.serviceReported(.sessionExpired(.umich))
        #expect(model.expiredSignIns.isEmpty)
        #expect(!model.banners.contains(.sessionExpired))
    }

    @Test("Signing out of the service clears its expired sign-in")
    func signOutClearsExpiry() {
        let (model, defaults) = makeTestModel(umichSignedIn: true)
        defer { defaults.remove() }
        model.serviceReported(.sessionExpired(.umich))
        model.signOutUMich()
        #expect(model.expiredSignIns.isEmpty)
        #expect(model.banners.isEmpty)
    }

    @Test("Signing in to the service again clears its expired sign-in")
    func signInClearsExpiry() async {
        let (model, defaults) = makeTestModel(umichSignedIn: true)
        defer { defaults.remove() }
        model.serviceReported(.sessionExpired(.umich))
        await model.signInUMich()
        #expect(model.banners.isEmpty)
    }

    @Test("An expired UMich sign-in clears itself once the owner signs in to UMich in a browser")
    func browserSignInClearsExpiry() async {
        let (model, defaults) = makeTestModel(umichSignedIn: true, umichBrowserSignsIn: true)
        defer { defaults.remove() }
        model.serviceReported(.sessionExpired(.umich))
        for _ in 0..<20 where !model.expiredSignIns.isEmpty {
            await Task.yield()
        }
        #expect(model.expiredSignIns.isEmpty)
        #expect(model.banners.isEmpty)
    }

    @Test("Signing in to one service leaves the other service's expired sign-in showing")
    func otherServiceKeepsExpiry() async {
        let (model, defaults) = makeTestModel(umichSignedIn: true, googleSignedIn: true)
        defer { defaults.remove() }
        model.serviceReported(.sessionExpired(.umich))
        await model.signInGoogle()
        #expect(model.expiredSignIns == [.umich])
        #expect(model.banners == [.sessionExpired])
    }

    @Test("A failed job shows the job banner until the owner dismisses it")
    func jobFailureShowsUntilDismissed() {
        let (model, defaults) = makeTestModel()
        defer { defaults.remove() }
        model.serviceReported(.jobFailedRepeatedly)
        #expect(model.banners == [.jobFailed])
        model.dismissJobFailure()
        #expect(model.banners.isEmpty)
    }

    @Test("Watching a source applies its events in order, and the banners follow")
    func watchAppliesEvents() async {
        let (model, defaults) = makeTestModel(
            services: [.sessionExpired(.umich), .jobFailedRepeatedly],
            umichSignedIn: true
        )
        defer { defaults.remove() }
        await model.watchServices()
        #expect(model.banners == [.jobFailed, .sessionExpired])
    }
}
