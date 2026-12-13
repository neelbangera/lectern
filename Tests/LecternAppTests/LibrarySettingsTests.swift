import Foundation
import Testing
@testable import LecternApp

@Suite("Library settings")
@MainActor
struct LibrarySettingsTests {
    @Test("A blank folder is refused as empty")
    func blankFolderRefused() {
        #expect(throws: LibrarySettingsError.emptyFolder) {
            try LibrarySettings.validated(folder: "   ", repository: "owner/lectern-library")
        }
    }

    @Test("A path that doesn't exist is refused as not a folder")
    func missingFolderRefused() {
        let missing = NSTemporaryDirectory() + "lectern-tests-\(UUID().uuidString)"
        #expect(throws: LibrarySettingsError.notAFolder) {
            try LibrarySettings.validated(folder: missing, repository: "owner/lectern-library")
        }
    }

    @Test("A path to a file is refused as not a folder")
    func fileRefused() throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "notes.txt")
        try "fake notes".write(to: file, atomically: true, encoding: .utf8)
        #expect(throws: LibrarySettingsError.notAFolder) {
            try LibrarySettings.validated(folder: file.path, repository: "owner/lectern-library")
        }
    }

    @Test("An existing folder and a repository are saved, with their text trimmed")
    func folderAndRepositorySaved() throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let settings = try LibrarySettings.validated(folder: "  \(folder.path)  ", repository: " owner/lectern-library ")
        #expect(settings.folderPath == folder.path)
        #expect(settings.repository == "owner/lectern-library")
    }

    @Test("A folder that starts with ~ is saved with the home folder in its place")
    func tildeExpanded() throws {
        let settings = try LibrarySettings.validated(folder: "~", repository: "owner/lectern-library")
        #expect(settings.folderPath == NSHomeDirectory())
    }

    @Test("A repository is refused unless it is owner/name, so a pasted token is refused", arguments: [
        "", "  ", "owner", "owner/", "/name", "owner/name/extra",
        "https://github.com/owner/name", "owner name/repo", "ghp_fake_token_example",
    ])
    func badRepositoryRefused(_ repository: String) {
        #expect(throws: LibrarySettingsError.invalidRepository) {
            try LibrarySettings.validated(folder: NSTemporaryDirectory(), repository: repository)
        }
    }

    @Test("Owner and repository names may use letters, digits, hyphens, underscores, and periods")
    func goodRepositoryAccepted() throws {
        let settings = try LibrarySettings.validated(folder: NSTemporaryDirectory(), repository: "Owner-1/lectern_library.v2")
        #expect(settings.repository == "Owner-1/lectern_library.v2")
    }

    @Test("Nothing is set on a fresh install")
    func freshInstallHasNoSettings() {
        let (model, defaults) = makeTestModel()
        defer { defaults.remove() }
        #expect(model.librarySettings.folderPath == nil)
        #expect(model.librarySettings.repository == nil)
    }

    @Test("Saved settings are kept in defaults, so a later launch reads them back")
    func savedSettingsPersist() throws {
        let (model, defaults) = makeTestModel()
        defer { defaults.remove() }
        try model.saveLibrarySettings(folder: NSTemporaryDirectory(), repository: "owner/lectern-library")
        #expect(model.librarySettings == LibrarySettings(defaults: defaults.defaults))
        #expect(LibrarySettings(defaults: defaults.defaults).repository == "owner/lectern-library")
    }

    @Test("A refused save changes neither the model nor the saved values")
    func refusedSaveChangesNothing() throws {
        let (model, defaults) = makeTestModel()
        defer { defaults.remove() }
        try model.saveLibrarySettings(folder: NSTemporaryDirectory(), repository: "owner/first")
        #expect(throws: LibrarySettingsError.invalidRepository) {
            try model.saveLibrarySettings(folder: NSTemporaryDirectory(), repository: "")
        }
        #expect(model.librarySettings.repository == "owner/first")
        #expect(LibrarySettings(defaults: defaults.defaults).repository == "owner/first")
    }

    @Test("Without a legacy lecture-transcripts folder, publishing starts immediately after saving settings")
    func freshUserDoesNotWaitForLegacyImport() throws {
        let (model, defaults) = makeTestModel(hasLegacyImportSource: false)
        defer { defaults.remove() }
        #expect(model.importSettled)
        try model.saveLibrarySettings(folder: NSTemporaryDirectory(), repository: "owner/lectern-library")
        #expect(model.publishingCheckout != nil)
    }

    @Test("With a legacy lecture-transcripts folder, publishing waits until the import is settled")
    func legacyUserWaitsUntilImportSettled() throws {
        let (model, defaults) = makeTestModel(hasLegacyImportSource: true)
        defer { defaults.remove() }
        #expect(!model.importSettled)
        try model.saveLibrarySettings(folder: NSTemporaryDirectory(), repository: "owner/lectern-library")
        #expect(model.publishingCheckout == nil)
        model.settleImport()
        #expect(model.publishingCheckout != nil)
    }

    @Test("Onboarding allows skipping Google Drive sign-in when not configured")
    func onboardingGoogleStepIsOptional() async {
        struct StubCatalog: LectureCatalog {
            let courses: [CatalogCourse]
            func discover() async throws -> [CatalogCourse] { courses }
        }
        let umich = FakeUMichSession(signedIn: true)
        let google = FakeGoogleDriveSession(signedIn: false)
        let catalog = StubCatalog(courses: [CatalogCourse(course: fakeCourse(), recordings: [])])
        let onboarding = OnboardingModel(umich: umich, google: google, source: catalog) { _ in }
        await onboarding.continueFromStep() // umich -> courses
        await onboarding.continueFromStep() // courses -> google (no discussion sections)
        #expect(onboarding.step == .google)
        #expect(onboarding.canContinue)
        await onboarding.continueFromStep() // google -> review without signing in
        #expect(onboarding.step == .review)
    }
}
