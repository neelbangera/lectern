import Foundation

/// A slide deck's file name in `lecture-transcripts`. `005-graph-walks.pdf` covers lecture 5, `007-008-sorting.pdf` lectures 7 and 8, and `05.5-midterm-review.pdf` discussion 5.5. A name with no leading number covers nothing.
///
/// `SlideDeckName` isn't used here: it reads a leading `NNN` as a discussion number unless the name starts with `lec`.
struct LegacySlideName: Equatable {
    /// Lecture numbers the deck covers, or nil when the name has no leading number.
    var lectures: ClosedRange<Int>?
    /// Discussion number, such as `5.5`, for a discussion deck with one.
    var discussion: Double?
    /// The number as it appears in file names, such as `07-08` or `05.5`, or empty when there is none.
    var label: String
    /// Library file stem without extension, such as `07-08-sorting`.
    var stem: String
    /// Topic as shown in the library, such as `Sorting`, or nil when the name has none.
    var topic: String?

    /// Reads `fileName`, a deck from the lecture folder or, when `isDiscussion`, from the discussions folder.
    init(fileName: String, isDiscussion: Bool) {
        let name = fileName.hasSuffix(".pdf") ? String(fileName.dropLast(4)) : fileName
        if isDiscussion, let match = name.wholeMatch(of: #/(\d{2,3})(?:\.(\d))?-(.+)/#), let number = Int(match.1) {
            let decimal = match.2.map { "." + $0 } ?? ""
            discussion = Double("\(number)\(decimal)")
            lectures = nil
            label = LibraryFormat.pad(number) + decimal
            stem = label + "-" + LibrarySlug.make(String(match.3))
            topic = Self.title(match.3)
        } else if !isDiscussion, let match = name.wholeMatch(of: #/(\d{2,3})(?:-(\d{2,3}))?-(.+)/#), let start = Int(match.1) {
            let end = max(start, match.2.flatMap { Int($0) } ?? start)
            lectures = start...end
            discussion = nil
            label = LibraryFormat.pad(start) + (end == start ? "" : "-" + LibraryFormat.pad(end))
            stem = label + "-" + LibrarySlug.make(String(match.3))
            topic = Self.title(match.3)
        } else {
            lectures = nil
            discussion = nil
            label = ""
            stem = LibrarySlug.make(name)
            topic = nil
        }
    }

    /// Hyphens become spaces and the first letter is capitalized: `sql-ddl` becomes `Sql ddl`.
    private static func title(_ slug: Substring) -> String {
        let text = slug.replacingOccurrences(of: "-", with: " ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}
