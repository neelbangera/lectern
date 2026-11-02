import Testing
@testable import LecternApp

@Suite("Launch tool check")
@MainActor
struct ToolCheckTests {
    @Test("A missing required tool is recorded and shows the tool banner")
    func missingRequiredToolShowsBanner() {
        let (model, defaults) = makeTestModel(installedTools: { $0 != "git" })
        defer { defaults.remove() }
        #expect(model.missingRequiredTools == ["git"])
        #expect(model.banners == [.toolMissing])
    }

    @Test("A missing LibreOffice, which is optional, shows no banner")
    func missingOptionalToolShowsNothing() {
        let (model, defaults) = makeTestModel(installedTools: { $0 != "soffice" })
        defer { defaults.remove() }
        #expect(model.missingRequiredTools.isEmpty)
        #expect(model.banners.isEmpty)
    }

    @Test("Every required tool missing is listed in check order, under one banner")
    func everyRequiredToolMissing() {
        let (model, defaults) = makeTestModel(installedTools: { _ in false })
        defer { defaults.remove() }
        #expect(model.missingRequiredTools == ["ffmpeg", "uv", "git"])
        #expect(model.banners == [.toolMissing])
    }

    @Test("With every tool found, no tool is listed and no banner shows")
    func everyToolFound() {
        let (model, defaults) = makeTestModel()
        defer { defaults.remove() }
        #expect(model.missingRequiredTools.isEmpty)
        #expect(model.banners.isEmpty)
    }
}
