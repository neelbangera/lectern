import Foundation
import LecternCore

/// A change to the library repository. `LibraryPublisher` writes the changes it is given as one commit per batch.
public enum LibraryChange: Sendable {
    /// Writes a lecture or discussion file. Only final transcripts in the chosen section are written. With `renamedFrom`, the old file moves first with `git mv`.
    case entry(LibraryEntry, renamedFrom: String? = nil)
    /// Writes another file at a repository path, such as a slide PDF or its extracted text.
    case file(path: String, contents: Data)
    /// Rewrites the root index and each course index from the full entry list, leaving out what isn't published.
    case indexes(courses: [Course], entries: [LibraryEntry])
    /// Commits a file that is already in the checkout, such as one the migration wrote.
    case written(path: String)
}
