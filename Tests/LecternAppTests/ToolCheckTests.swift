import Testing
@testable import LecternApp

@Suite("Launch tool check")
@MainActor
struct ToolCheckTests {
    @Test("Missing optional tools (git, soffice) never block launch or show a banner")
    func missingOptionalToolsShowNothing() {
        let (model, defaults) = makeTestModel(installedTools: { _ in false })
        defer { defaults.remove() }
        #expect(model.missingRequiredTools.isEmpty)
        #expect(model.banners.isEmpty)
    }

    @Test("With every tool found, no tool is listed and no banner shows")
    func everyToolFound() {
        let (model, defaults) = makeTestModel()
        defer { defaults.remove() }
        #expect(model.missingRequiredTools.isEmpty)
        #expect(model.banners.isEmpty)
    }
}
