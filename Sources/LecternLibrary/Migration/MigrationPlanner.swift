import Foundation
import LecternCore

/// Plans every course, then the root index. Files outside the course folders are listed as skipped.
struct MigrationPlanner {
    /// Courses to migrate, each with its folder.
    let courses: [MigrationCourse]
    /// The old folder, read only.
    let legacy: LegacyFolder
    /// Leccap recordings, read only. Discussions filed under a section are matched to them by date.
    let recordings: [Recording]

    /// Builds the plan from the files in the old folder.
    func plan() throws -> MigrationPlan {
        let paths = try legacy.files()
        let folders = Set(courses.map(\.folder))
        var items = paths
            .filter { !folders.contains(LegacyFolder.firstComponent(of: $0)) }
            .map {
                MigrationItem(course: "", kind: .other, sources: [$0], destination: nil, status: .skipped("outside the course folders: repository tooling, not library content"))
            }
        var files: [MigrationFile] = []

        for migration in courses {
            guard paths.contains(where: { $0.hasPrefix(migration.folder + "/") }) else {
                items.append(MigrationItem(course: migration.course.code, kind: .other, sources: [migration.folder], destination: nil, status: .skipped("no folder named \(migration.folder) in lecture-transcripts")))
                continue
            }
            let result = try CourseMigration(migration: migration, legacy: legacy, paths: paths, recordings: recordings).plan()
            items += result.items
            files += result.files
        }
        files.append(MigrationFile(path: LibraryPath.rootIndex, content: .text(LibraryIndex.root(courses: courses.map(\.course)))))

        return MigrationPlan(items: Self.flagSharedPaths(items), files: files, legacyRoot: legacy.root.path, courses: courses)
    }

    /// Marks each item that shares its new path with another item, so two files never compete for one path.
    private static func flagSharedPaths(_ items: [MigrationItem]) -> [MigrationItem] {
        var counts: [String: Int] = [:]
        for case let destination? in items.map(\.destination) {
            counts[destination, default: 0] += 1
        }
        return items.map { item in
            var item = item
            if let destination = item.destination, counts[destination, default: 0] > 1 {
                item.status = item.status.adding("same new path as another item")
            }
            return item
        }
    }
}
