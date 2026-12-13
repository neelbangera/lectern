import Foundation

/// The old `lecture-transcripts` folder, read only: which files it holds and their text.
struct LegacyFolder {
    /// Folder that holds one folder per course, such as `demo301`.
    let root: URL

    /// Every regular file under `root`, as a sorted path relative to it. `.git` is left out. Other hidden files are kept, so they can be listed as skipped.
    func files() throws -> [String] {
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: []) else {
            return []
        }
        let base = root.standardizedFileURL.pathComponents.count
        var paths: [String] = []
        for case let url as URL in walker {
            if url.lastPathComponent == ".git" {
                walker.skipDescendants()
                continue
            }
            guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            paths.append(url.standardizedFileURL.pathComponents.dropFirst(base).joined(separator: "/"))
        }
        return paths.sorted()
    }

    /// Text of the old file at `path`, read as UTF-8.
    func text(_ path: String) throws -> String {
        try String(contentsOf: url(path), encoding: .utf8)
    }

    /// File URL of an old path, such as `demo301/001.md`.
    func url(_ path: String) -> URL {
        root.appending(path: path, directoryHint: .notDirectory)
    }

    /// The first part of a path, such as `demo301` for `demo301/001.md`.
    static func firstComponent(of path: String) -> String {
        String(path.prefix { $0 != "/" })
    }
}
