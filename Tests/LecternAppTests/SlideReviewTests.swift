import Foundation
import LecternCore
import LecternLibrary
import LecternSlides
import Synchronization
import Testing
@testable import LecternApp

/// A Drive folder with fixed listings. These tests never download, so `download` always fails.
private struct ListingDrive: DriveClient {
    let files: [DriveFile]

    func listFiles(inFolder folderID: String) async throws -> [DriveFile] {
        files
    }

    func download(_ file: DriveFile, to destination: URL) async throws {
        throw SlideSyncError.downloadFailed
    }
}

@Suite("Slide sync review")
struct SlideReviewTests {
    @Test("A sync reports a deck whose name needs a check and a file that didn't sync, and the review names both")
    func syncReportsReviewItems() async throws {
        let modified = septemberDate(day: 1)
        let harness = try PipelineHarness(drive: ListingDrive(files: [
            DriveFile(id: "deck-1", name: "midterm-review.pdf", mimeType: "application/pdf", modifiedTime: modified),
            DriveFile(id: "notes-1", name: "notes.zip", mimeType: "application/zip", modifiedTime: modified),
        ]))
        let database = harness.database
        try database.setCourseSettings(
            CourseSettings(discussionChoice: .section("011"), slideFolderID: "fake-folder"), courseID: 1
        )
        // The stored copy matches Drive, so the sync skips it and only the name check remains.
        let pdf = harness.folder.appending(path: "midterm-review.pdf")
        try Data("fake pdf\n".utf8).write(to: pdf)
        try DatabaseSlideDeckStore(database: database).saveDecks([
            SlideDeckRecord(
                driveFileID: "deck-1", fileName: "midterm-review.pdf", modifiedTime: modified, stem: "midterm-review",
                lectures: nil, discussion: nil, topic: "Midterm Review", pdfPath: pdf.path,
                textPath: harness.folder.appending(path: "midterm-review.md").path, nameIssue: .notMapped
            ),
        ], inFolder: "fake-folder")

        let reports = Mutex<[SlideSyncReport]>([])
        var work = harness.work
        work.slideReport = { _, report in reports.withLock { $0.append(report) } }
        _ = try await work.run(.syncSlides(courseID: 1), publisher: nil)

        let report = try #require(reports.withLock { $0.first })
        #expect(report.needsReview.map(\.fileName) == ["midterm-review.pdf"])
        #expect(report.issues == [SlideSyncIssue(fileName: "notes.zip", error: .unsupportedType)])

        let course = try #require(try database.courses().first)
        let review = SlideReview(course: course, report: report)
        #expect(review.needsReview == ["midterm-review.pdf"])
        #expect(review.issues == ["notes.zip (The file isn't a PDF, Google Slides, or PowerPoint file.)"])
        #expect(!review.isEmpty)
    }
}

@Suite("AppBanner slide review")
struct SlideReviewBannerTests {
    /// The banners for a state with only slide reviews to show, for a course with id 1.
    private func banners(_ reviews: [SlideReview], followed: Bool = true) -> [AppBanner] {
        let course = Course(
            id: 1, code: "DEMO 101", slug: "demo101", term: "Fall 2030", termSlug: "fall-2030",
            sitekey: "fakesite", isFollowed: followed
        )
        return AppBanner.current(
            developmentPath: nil,
            failure: nil,
            publishFailed: false,
            courses: [course],
            offered: OfferedSections(),
            umichSignedIn: true,
            googleSignedIn: true,
            slideReviews: reviews
        )
    }

    @Test("Decks whose names need a check show the review banner with their file names")
    func needsReviewShowsBanner() throws {
        let review = SlideReview(courseID: 1, code: "DEMO 101", needsReview: ["midterm-review.pdf"], issues: [])
        let shown = banners([review])
        #expect(shown == [.slideReview(review)])
        #expect(try #require(shown.first).message == "DEMO 101 slides need a name check: midterm-review.pdf. Check their names in Drive.")
    }

    @Test("Files that didn't sync appear in the same banner, and a clean review shows none")
    func issuesShowBannerAndCleanReviewShowsNone() {
        let failed = SlideReview(
            courseID: 1, code: "DEMO 101", needsReview: [],
            issues: ["notes.zip (The file isn't a PDF, Google Slides, or PowerPoint file.)"]
        )
        #expect(banners([failed]).first?.message == "DEMO 101 slide files didn't sync and will be retried: notes.zip (The file isn't a PDF, Google Slides, or PowerPoint file.).")

        let clean = SlideReview(courseID: 1, code: "DEMO 101", needsReview: [], issues: [])
        #expect(banners([clean]).isEmpty)
    }

    @Test("A review left for a course the owner unfollowed shows no banner")
    func unfollowedCourseShowsNoBanner() {
        let review = SlideReview(courseID: 1, code: "DEMO 101", needsReview: ["midterm-review.pdf"], issues: [])
        #expect(banners([review], followed: false).isEmpty)
    }
}
