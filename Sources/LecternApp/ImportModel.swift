import Foundation
import LecternCore
import LecternLibrary
import LecternSlides
import Observation

/// The one-time import of `lecture-transcripts` into the library: a dry run for the owner to read, then the write and a push after approval (T-23's plan, run from Settings).
@MainActor
@Observable
final class ImportModel {
    /// Where the import is.
    enum Stage: Equatable {
        /// Nothing planned yet.
        case idle
        case planning
        /// The dry run is ready for review.
        case review
        case writing
        /// The files are written and queued for a push.
        case done(fileCount: Int)
        case failed(String)
    }

    /// The old repository's checkout, read only.
    static let legacyRoot = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Documents/lecture-transcripts")

    private(set) var stage: Stage = .idle
    /// The dry-run report, once planned.
    private(set) var summary = ""
    private var plan: MigrationPlan?
    private let app: AppModel

    init(app: AppModel) {
        self.app = app
    }

    /// Plans the import for the followed courses, each from the old folder named by its slug, such as `eecs484`. Nothing is written.
    func makePlan() async {
        stage = .planning
        do {
            let courses = app.followedCourses.map { MigrationCourse(folder: $0.slug, course: $0) }
            let recordings = try await app.followedRecordings()
            let root = Self.legacyRoot
            let plan = try await Task.detached {
                try LibraryMigration.plan(courses: courses, legacyRoot: root, recordings: recordings)
            }.value
            self.plan = plan
            summary = plan.summary
            stage = .review
        } catch {
            stage = .failed(UserMessage.text(for: error))
        }
    }

    /// Writes the reviewed plan into the library folder, then commits and pushes it. Publishing starts afterwards.
    func approve() async {
        guard let plan, let folder = app.librarySettings.folderPath else { return }
        stage = .writing
        do {
            let library = URL(fileURLWithPath: folder, isDirectory: true)
            let written = try await Task.detached {
                try plan.write(to: library) { try SlideTextExtractor.extract(from: $0).markdown }
            }.value
            app.settleImport()
            await app.environment.background.publishWritten(written)
            stage = .done(fileCount: written.count)
        } catch {
            stage = .failed(UserMessage.text(for: error))
        }
    }
}
extension ImportModel: Identifiable {}
