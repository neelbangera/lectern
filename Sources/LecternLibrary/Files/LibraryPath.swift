import LecternCore

/// Repository paths for course folders and for the links between library files.
public enum LibraryPath {
    /// Folder of a course, such as `fall-2030/demo101`.
    public static func courseFolder(_ course: Course) -> String {
        "\(course.termSlug)/\(course.slug)"
    }

    /// Path of a course's index, such as `fall-2030/demo101/README.md`.
    public static func courseIndex(_ course: Course) -> String {
        "\(courseFolder(course))/README.md"
    }

    /// Path of the root index.
    public static let rootIndex = "README.md"

    /// Link from the file at `source` to `target`, both repository paths, such as `../slides/05-graph-walks.pdf`.
    public static func relative(from source: String, to target: String) -> String {
        let sourceFolder = source.split(separator: "/").dropLast()
        let targetParts = target.split(separator: "/")
        let targetFolder = targetParts.dropLast()
        var shared = 0
        while shared < sourceFolder.count, shared < targetFolder.count, sourceFolder[shared] == targetFolder[shared] {
            shared += 1
        }
        let climbs = Array(repeating: "..", count: sourceFolder.count - shared)
        let rest = targetParts[shared...].map { String($0) }
        return (climbs + rest).joined(separator: "/")
    }
}
