import Foundation
import LecternLibrary
import Testing
@testable import LecternApp

@Suite("Library courses")
@MainActor
struct LibraryEmptyStateTests {
    @Test("With no followed course, the library has no courses to list, so it shows its empty state")
    func noFollowedCourses() async throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appending(path: "lectern.sqlite").path
        try LocalDatabase(path: path).upsertCourse(fakeCourse(isFollowed: false))

        let (model, defaults) = makeTestModel(databasePath: path)
        defer { defaults.remove() }
        await model.start()
        #expect(model.followedCourses.isEmpty)
    }

    @Test("Only followed courses are listed")
    func onlyFollowedCoursesListed() async throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let path = folder.appending(path: "lectern.sqlite").path
        let database = try LocalDatabase(path: path)
        try database.upsertCourse(fakeCourse(id: 1))
        var unfollowed = fakeCourse(id: 2, isFollowed: false)
        unfollowed.code = "FAKE 202"
        unfollowed.slug = "fake-202"
        try database.upsertCourse(unfollowed)

        let (model, defaults) = makeTestModel(databasePath: path)
        defer { defaults.remove() }
        await model.start()
        #expect(model.followedCourses.map(\.id) == [1])
    }
}
