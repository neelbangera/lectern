import Foundation

/// What an old file is, from its path inside its course folder.
enum LegacyRole: Equatable {
    /// A lecture transcript: the plain copy (`001.md`) or the timestamped copy (`timestamped/001.md`).
    case lecture(Int, timed: Bool)
    /// A discussion transcript: the plain copy or the timestamped copy.
    case discussion(Int, timed: Bool)
    /// A lecture slide deck, by file name.
    case lectureSlides(String)
    /// A discussion slide deck, by file name.
    case discussionSlides(String)
    /// A reading, by its path under `readings/`, such as `background/01-ntp.pdf`.
    case reading(String)
    /// A note, by its path under `notes/`.
    case note(String)
    /// Anything else in a course folder.
    case unknown

    /// Classifies `path`, which is relative to the course folder.
    init(relative path: String) {
        if let match = path.wholeMatch(of: #/(\d{3})\.md/#), let number = Int(match.1) {
            self = .lecture(number, timed: false)
        } else if let match = path.wholeMatch(of: #/timestamped\/(\d{3})\.md/#), let number = Int(match.1) {
            self = .lecture(number, timed: true)
        } else if let match = path.wholeMatch(of: #/discussions\/(\d{3})\.md/#), let number = Int(match.1) {
            self = .discussion(number, timed: false)
        } else if let match = path.wholeMatch(of: #/discussions\/timestamped\/(\d{3})\.md/#), let number = Int(match.1) {
            self = .discussion(number, timed: true)
        } else if let match = path.wholeMatch(of: #/slides\/discussions\/([^\/]+\.pdf)/#) {
            self = .discussionSlides(String(match.1))
        } else if let match = path.wholeMatch(of: #/slides\/([^\/]+\.pdf)/#) {
            self = .lectureSlides(String(match.1))
        } else if let match = path.wholeMatch(of: #/readings\/(.+\.pdf)/#) {
            self = .reading(String(match.1))
        } else if let match = path.wholeMatch(of: #/notes\/([^\/]+\.md)/#) {
            self = .note(String(match.1))
        } else {
            self = .unknown
        }
    }
}
