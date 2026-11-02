import Foundation
import LecternCore
import LecternLibrary
import Testing
@testable import LecternApp

@Suite("Renaming recordings")
@MainActor
struct LibraryRenameTests {
    @Test("Whitespace around a typed name is trimmed")
    func trimsTypedName() {
        #expect(LibraryModel.renameOverride(from: "  Week one notes \n") == "Week one notes")
    }

    @Test("A blank name clears the rename")
    func blankNameClears() {
        #expect(LibraryModel.renameOverride(from: "") == nil)
        #expect(LibraryModel.renameOverride(from: " \t ") == nil)
    }

    @Test("A saved rename is the row's display name, and a recording without one shows its standard name")
    func listingShowsRename() {
        var renamed = fakeLectureRecording(id: 1)
        renamed.renameOverride = "Week one notes"
        let plain = fakeLectureRecording(id: 2)

        let rows = LibraryListing.rows(course: fakeCourse(), recordings: [renamed, plain], showAllSections: false, showHidden: false)
        let renamedRow = rows.first { $0.id == 1 }
        let plainRow = rows.first { $0.id == 2 }
        #expect(renamedRow?.displayName == "Week one notes")
        #expect(renamedRow?.rename == "Week one notes")
        #expect(plainRow?.rename == nil)
        #expect(plainRow?.displayName.isEmpty == false)
        #expect(plainRow?.displayName != "Week one notes")
    }

    @Test("A rename is saved and shows in the list, and a blank rename brings the standard name back")
    func renameThroughStore() async throws {
        let (model, folder) = try makeSeededLibrary(recordings: [fakeLectureRecording(id: 1)])
        defer { try? FileManager.default.removeItem(at: folder) }
        let course = fakeCourse()
        await model.load(courseID: course.id)
        let standardName = try #require(model.rows(for: course).first?.displayName)

        await model.rename(recordingID: 1, to: "  Week one notes  ")
        #expect(model.rows(for: course).first?.displayName == "Week one notes")
        #expect(model.rows(for: course).first?.rename == "Week one notes")
        #expect(model.errorMessage == nil)

        await model.rename(recordingID: 1, to: "   ")
        #expect(model.rows(for: course).first?.displayName == standardName)
        #expect(model.rows(for: course).first?.rename == nil)
    }

    @Test("A rename of a recording that isn't saved sets the error message and changes nothing")
    func unknownRecordingReportsError() async throws {
        let (model, folder) = try makeSeededLibrary(recordings: [fakeLectureRecording(id: 1)])
        defer { try? FileManager.default.removeItem(at: folder) }
        await model.load(courseID: fakeCourse().id)
        await model.rename(recordingID: 999, to: "Not saved")
        #expect(model.errorMessage != nil)
        #expect(model.rows(for: fakeCourse()).first?.rename == nil)
    }

    /// A library model over a throwaway database with one fake course and the given recordings. The caller removes the folder.
    private func makeSeededLibrary(recordings: [Recording]) throws -> (LibraryModel, URL) {
        let folder = try makeTemporaryFolder()
        let path = folder.appending(path: "lectern.sqlite").path
        let database = try LocalDatabase(path: path)
        try database.upsertCourse(fakeCourse())
        try database.upsertRecordings(recordings)
        return (LibraryModel(store: LibraryStore(path: path)), folder)
    }
}
