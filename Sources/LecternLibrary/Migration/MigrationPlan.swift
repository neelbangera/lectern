import Foundation

/// The planned import: each old file's item, the files the write step would create, and a summary for review.
public struct MigrationPlan: Sendable {
    /// Every old file, or each lecture or discussion built from two, with its new path and status. Skipped items stay in the list.
    public let items: [MigrationItem]
    /// Files that `write(to:slideText:)` creates, with where their bytes come from.
    public let files: [MigrationFile]
    /// The old folder the plan was read from.
    public let legacyRoot: String
    /// The courses in the plan, in order.
    let courses: [MigrationCourse]

    /// Creates a plan. Only the planner makes plans.
    init(items: [MigrationItem], files: [MigrationFile], legacyRoot: String, courses: [MigrationCourse]) {
        self.items = items
        self.files = files
        self.legacyRoot = legacyRoot
        self.courses = courses
    }

    /// Creates the planned files under `library`, such as `~/Documents/lectern-library`, and returns the paths written. Throws before writing anything if a path already exists, except the root index, which replaces the placeholder `README.md` a new repository starts with. Slide text is written only when `slideText` is given. Git isn't touched, so the owner commits the result.
    public func write(to library: URL, slideText: SlideTextExtractor? = nil) throws -> [String] {
        let targets = files.filter { file in
            if case .slideText = file.content {
                return slideText != nil
            }
            return true
        }
        var seen = Set<String>()
        for file in targets where !seen.insert(file.path).inserted {
            throw MigrationError.alreadyExists(file.path)
        }
        for file in targets where file.path != LibraryPath.rootIndex && FileManager.default.fileExists(atPath: library.appending(path: file.path).path) {
            throw MigrationError.alreadyExists(file.path)
        }

        var written: [String] = []
        for file in targets {
            let destination = library.appending(path: file.path, directoryHint: .notDirectory)
            let data: Data
            switch file.content {
            case .text(let text):
                data = Data(text.utf8)
            case .copy(let source):
                data = try Data(contentsOf: source)
            case .slideText(let source):
                guard let slideText else { continue }
                data = Data(try slideText(source).utf8)
            }
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: destination, options: file.path == LibraryPath.rootIndex ? .atomic : .withoutOverwriting)
            written.append(file.path)
        }
        return written
    }
}
