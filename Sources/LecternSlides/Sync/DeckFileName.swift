import Foundation
import LecternCore

/// Maps a Drive file name with T-06 and flags the gaps T-06 leaves, without changing T-06.
enum DeckFileName {
    /// A file's mapping, with the issue to show the owner when the name needs a check.
    struct Mapping: Equatable {
        let lectures: ClosedRange<Int>?
        let discussion: Double?
        let stem: String
        let issue: DeckNameIssue?
    }

    /// Maps `fileName`, using the first slide's `title` when the name's topic is an abbreviation.
    static func map(_ fileName: String, title: String?) -> Mapping {
        let name = normalized(fileName)
        let deck = SlideDeckName(fileName: name, title: title)

        let issue: DeckNameIssue?
        if deck.lectures == nil && deck.discussion == nil {
            issue = .notMapped
        } else if deck.lectures == nil && name.prefixMatch(of: /[0-9]{3}(?![0-9])/) != nil {
            issue = .ambiguousNumber
        } else if title == nil && SlideDeckName(fileName: name, title: "Probe").stem != deck.stem {
            // T-06 uses the title only for abbreviations, so a probe title shows whether it was needed.
            issue = .noTitle
        } else {
            issue = nil
        }
        return Mapping(lectures: deck.lectures, discussion: deck.discussion, stem: deck.stem, issue: issue)
    }

    /// Joins `lec 06` or `lec-06` into `lec06`. T-06 splits on spaces, so `Lec 06 RA.pdf` would otherwise go unmapped.
    static func normalized(_ fileName: String) -> String {
        fileName.replacing(/\blec[\s_-]+([0-9]+)/.ignoresCase()) { "lec\($0.1)" }
    }
}
