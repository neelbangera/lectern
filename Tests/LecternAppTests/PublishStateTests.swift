import Foundation
import Testing
@testable import LecternApp

@Suite("Publish state")
@MainActor
struct PublishStateTests {
    @Test("A failed publish sets the publish-failed state")
    func failureSetsState() {
        let (model, defaults) = makeTestModel()
        defer { defaults.remove() }
        model.publishReported(.failed(FakePublishError()))
        #expect(model.publishFailed)
    }

    @Test("A successful publish after a failure clears the publish-failed state")
    func successClearsState() {
        let (model, defaults) = makeTestModel()
        defer { defaults.remove() }
        model.publishReported(.failed(FakePublishError()))
        model.publishReported(.succeeded)
        #expect(!model.publishFailed)
    }

    @Test("A successful publish with no earlier failure leaves the state clear")
    func successWithoutFailureStaysClear() {
        let (model, defaults) = makeTestModel()
        defer { defaults.remove() }
        model.publishReported(.succeeded)
        #expect(!model.publishFailed)
    }

    @Test("Watching a source that ends on a failure leaves the publish-failed state set")
    func watchEndingOnFailure() async {
        let (model, defaults) = makeTestModel(publishing: [.succeeded, .failed(FakePublishError())])
        defer { defaults.remove() }
        await model.watchPublishing()
        #expect(model.publishFailed)
    }

    @Test("Watching a source that ends on a success leaves the publish-failed state clear")
    func watchEndingOnSuccess() async {
        let (model, defaults) = makeTestModel(publishing: [.failed(FakePublishError()), .succeeded])
        defer { defaults.remove() }
        await model.watchPublishing()
        #expect(!model.publishFailed)
    }

    @Test("A publish error's text, with a URL and a token, reaches no banner")
    func leakyErrorTextReachesNoBanner() {
        #expect(LeakyPublishError().localizedDescription.contains("fake-token"))
        let (model, defaults) = makeTestModel()
        defer { defaults.remove() }
        model.publishReported(.failed(LeakyPublishError()))
        #expect(model.banners == [.publishFailed])
        let text = model.banners.map(\.message).joined()
        #expect(!text.contains("fake-token"))
        #expect(!text.contains("https://"))
    }
}
