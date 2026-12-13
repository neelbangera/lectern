import Foundation
import LecternCore

/// Plans one course: pairs and checks its transcripts, matches slide decks to lectures and discussions, and copies its readings and notes.
struct CourseMigration {
    /// The course and its old folder.
    let migration: MigrationCourse
    /// The old folder, read only.
    let legacy: LegacyFolder
    /// Every old path in `lecture-transcripts`, sorted. Only this course's folder is used.
    let paths: [String]
    /// Leccap recordings of every course. Only this course's discussions are matched to them, by date.
    let recordings: [Recording]

    /// What the course adds to the plan.
    struct Result {
        var items: [MigrationItem] = []
        var files: [MigrationFile] = []
    }

    /// Plans the course's files.
    func plan() throws -> Result {
        let course = migration.course
        let folder = LibraryPath.courseFolder(course)
        let prefix = migration.folder + "/"
        var result = Result()
        var lectureCopies: [Int: TranscriptPair] = [:]
        var discussionCopies: [Int: TranscriptPair] = [:]
        var decks: [SlideDeck] = []

        for path in paths where path.hasPrefix(prefix) {
            let relative = String(path.dropFirst(prefix.count))
            switch LegacyRole(relative: relative) {
            case .lecture(let number, let timed):
                lectureCopies[number, default: TranscriptPair()].set(path, timed: timed)
            case .discussion(let number, let timed):
                discussionCopies[number, default: TranscriptPair()].set(path, timed: timed)
            case .lectureSlides:
                decks.append(SlideDeck(source: path, folder: folder, isDiscussion: false))
            case .discussionSlides:
                decks.append(SlideDeck(source: path, folder: folder, isDiscussion: true))
            case .reading(let name):
                let destination = "\(folder)/readings/\(name)"
                result.items.append(MigrationItem(course: course.code, kind: .reading, sources: [path], destination: destination, status: .ready))
                result.files.append(MigrationFile(path: destination, content: .copy(legacy.url(path))))
            case .note(let name):
                let destination = "\(folder)/notes/\(name)"
                result.items.append(MigrationItem(course: course.code, kind: .note, sources: [path], destination: destination, status: .ready))
                result.files.append(MigrationFile(path: destination, content: .copy(legacy.url(path))))
            case .unknown:
                result.items.append(MigrationItem(course: course.code, kind: .other, sources: [path], destination: nil, status: .skipped("not a known file in a course folder")))
            }
        }

        var entries: [LibraryEntry] = []
        // Numbers whose transcript Lectern publishes itself, so their decks still count as matched.
        var lectureNumbers = Set<Int>()
        var discussionNumbers = Set<Int>()
        for (number, pair) in lectureCopies.sorted(by: { $0.key < $1.key }) {
            let deck = decks.first { !$0.isDiscussion && $0.name.lectures?.contains(number) == true }
            let built = try transcriptItem(recording: .lecture, number: number, pair: pair, deck: deck)
            result.items.append(built.item)
            if let entry = built.entry {
                entries.append(entry)
            }
            if built.leftToLectern {
                lectureNumbers.insert(number)
            }
        }
        for (number, pair) in discussionCopies.sorted(by: { $0.key < $1.key }) {
            let deck = decks.first { $0.isDiscussion && $0.name.discussion == Double(number) }
            let built = try transcriptItem(recording: .discussion, number: number, pair: pair, deck: deck)
            result.items.append(built.item)
            if let entry = built.entry {
                entries.append(entry)
            }
            if built.leftToLectern {
                discussionNumbers.insert(number)
            }
        }
        for entry in entries {
            result.files.append(MigrationFile(path: entry.path, content: .text(entry.markdown)))
        }

        lectureNumbers.formUnion(entries.filter { $0.kind == .lecture }.compactMap(\.number))
        discussionNumbers.formUnion(entries.filter { $0.kind == .discussion }.compactMap(\.number))
        for deck in decks {
            let status = deckStatus(deck, among: decks, lectureNumbers: lectureNumbers, discussionNumbers: discussionNumbers)
            if case .skipped = status {
                result.items.append(MigrationItem(course: course.code, kind: deck.kind, sources: [deck.source], destination: nil, status: status))
                continue
            }
            result.items.append(MigrationItem(course: course.code, kind: deck.kind, sources: [deck.source], destination: deck.destination, status: status))
            result.files.append(MigrationFile(path: deck.destination, content: .copy(legacy.url(deck.source))))
            result.files.append(MigrationFile(path: deck.textDestination, content: .slideText(legacy.url(deck.source))))
        }

        result.files.append(MigrationFile(path: LibraryPath.courseIndex(course), content: .text(LibraryIndex.course(course, entries: entries))))
        return result
    }

    /// The item and entry for one lecture or discussion number. Its timestamped copy is the body, checked against its plain copy and its front matter, and linked to its slide deck. A copy of a recording Lectern already has a final transcript for is left to Lectern, which publishes it under its own name; a copy of any other matched recording takes Lectern's number and topic.
    private func transcriptItem(recording: RecordingKind, number: Int, pair: TranscriptPair, deck: SlideDeck?) throws -> (item: MigrationItem, entry: LibraryEntry?, leftToLectern: Bool) {
        let course = migration.course
        let kind: MigrationKind = recording == .lecture ? .lecture : .discussion
        let sources = pair.paths
        func skip(_ reason: String, leftToLectern: Bool = false) -> (item: MigrationItem, entry: LibraryEntry?, leftToLectern: Bool) {
            (MigrationItem(course: course.code, kind: kind, sources: sources, destination: nil, status: .skipped(reason)), nil, leftToLectern)
        }

        if recording == .discussion, course.discussionChoice == .none {
            return skip("discussions aren't migrated: the discussion choice is none")
        }
        guard let timedPath = pair.timed else {
            return skip("only a plain copy, which has no [mm:ss] timestamps")
        }
        let timed = LegacyTranscript(text: try legacy.text(timedPath))
        guard let date = timed.date else {
            return skip("front matter has no valid date")
        }
        guard !timed.segments.isEmpty else {
            return skip("no captions")
        }

        var reasons: [String] = []
        if let plainPath = pair.plain {
            let plain = LegacyTranscript(text: try legacy.text(plainPath))
            if plain.words != timed.words {
                reasons.append("plain copy has \(plain.words.count) words, timestamped copy has \(timed.words.count)")
            }
        }
        if timed.frontMatter["course"] != course.code {
            reasons.append("front matter says course \(timed.frontMatter["course"] ?? "none")")
        }
        let term = (timed.frontMatter["term"] ?? "").split(separator: "-").reversed().joined(separator: " ")
        if term.lowercased() != course.term.lowercased() {
            reasons.append("front matter says term \(term)")
        }
        if Int(timed.frontMatter["lecture"] ?? "") != number {
            reasons.append("front matter says lecture \(timed.frontMatter["lecture"] ?? "none")")
        }
        if timed.untimedLines > 0 {
            reasons.append("\(timed.untimedLines) lines have no timestamp")
        }
        var section: String?
        var start = MigrationStatus.ready
        var matched: Recording?
        if recording == .discussion {
            switch course.discussionChoice {
            case .all:
                reasons.append("lecture-transcripts doesn't record sections, so it's filed under unsorted")
            case .section(let chosen):
                section = chosen
                let match = DiscussionSectionMatch(date: date, section: chosen, courseID: course.id, recordings: recordings)
                if let reason = match.unmatchedReason {
                    start = .unmatched(reason)
                }
                matched = match.recording
            case .none:
                break
            }
        } else {
            let lectures = recordings.filter { $0.courseID == course.id && $0.kind == .lecture && $0.number == number && !$0.isJunk }
            matched = lectures.count == 1 ? lectures[0] : nil
        }
        if let matched {
            if matched.isHidden {
                return skip("hidden in Lectern")
            }
            if matched.transcriptState == .final {
                return skip("Lectern publishes its own transcript of this recording, under Lectern's name", leftToLectern: true)
            }
        }

        let entry = LibraryEntry(
            course: course,
            kind: recording,
            number: matched?.number ?? number,
            section: section,
            // Lectern's name for a matched recording, so its later publish lands on the same file.
            topic: matched.map { $0.renameOverride ?? $0.topic } ?? deck?.name.topic,
            date: date,
            duration: timed.segments.last?.start ?? 0,
            slidesPath: deck?.destination,
            slideTextPath: deck?.textDestination,
            transcript: timed.segments
        )
        if entry.topic == nil {
            reasons.append("no topic, so it is Untitled")
        }
        let status = reasons.reduce(start) { $0.adding($1) }
        return (MigrationItem(course: course.code, kind: kind, sources: sources, destination: entry.path, status: status), entry, false)
    }

    /// Whether a slide deck pairs with a transcript. A deck with no transcript is unmatched, and a deck that overlaps another deck is flagged.
    private func deckStatus(_ deck: SlideDeck, among decks: [SlideDeck], lectureNumbers: Set<Int>, discussionNumbers: Set<Int>) -> MigrationStatus {
        if deck.isDiscussion {
            if migration.course.discussionChoice == .none {
                return .skipped("discussions aren't migrated: the discussion choice is none")
            }
            guard let number = deck.name.discussion else {
                return .unmatched("no discussion number in the file name")
            }
            var status = MigrationStatus.ready
            let matched = number == number.rounded() && discussionNumbers.contains(Int(number))
            if !matched {
                status = .unmatched("no migrated transcript for discussion \(deck.name.label)")
            }
            if decks.contains(where: { $0.isDiscussion && $0.source != deck.source && $0.name.discussion == number }) {
                status = status.adding("same discussion number as another deck")
            }
            return status
        }

        guard let lectures = deck.name.lectures else {
            return .unmatched("no lecture number in the file name, so it isn't linked to a lecture")
        }
        var status = MigrationStatus.ready
        let missing = lectures.filter { !lectureNumbers.contains($0) }
        if !missing.isEmpty {
            status = .unmatched("no migrated transcript for lecture \(missing.map { LibraryFormat.pad($0) }.joined(separator: ", "))")
        }
        if decks.contains(where: { !$0.isDiscussion && $0.source != deck.source && $0.name.lectures?.overlaps(lectures) == true }) {
            status = status.adding("covers lectures that another deck also covers")
        }
        return status
    }
}

/// The plain and timestamped copies of one lecture or discussion, as full old paths.
struct TranscriptPair {
    /// The plain copy, when there is one.
    var plain: String?
    /// The timestamped copy, when there is one.
    var timed: String?

    /// The old paths that exist, plain copy first.
    var paths: [String] { [plain, timed].compactMap { $0 } }

    /// Records `path` as the timestamped copy or the plain copy.
    mutating func set(_ path: String, timed isTimed: Bool) {
        if isTimed {
            timed = path
        } else {
            plain = path
        }
    }
}

/// A slide deck in the old folder, with the library paths it moves to.
struct SlideDeck {
    /// Full old path, such as `demo301/slides/005-graph-walks.pdf`.
    let source: String
    /// The parsed file name.
    let name: LegacySlideName
    /// Whether the deck is in the discussions folder.
    let isDiscussion: Bool
    /// Library path of the PDF, such as `fall-2026/demo301/slides/05-graph-walks.pdf`.
    let destination: String
    /// Library path of the extracted text, next to the PDF.
    let textDestination: String

    /// Reads the deck at `source`, which is filed under the library course folder `folder`.
    init(source: String, folder: String, isDiscussion: Bool) {
        self.source = source
        self.isDiscussion = isDiscussion
        name = LegacySlideName(fileName: URL(fileURLWithPath: source).lastPathComponent, isDiscussion: isDiscussion)
        let directory = isDiscussion ? "slides/discussions" : "slides"
        destination = "\(folder)/\(directory)/\(name.stem).pdf"
        textDestination = "\(folder)/\(directory)/\(name.stem).md"
    }

    /// The item kind for this deck.
    var kind: MigrationKind {
        isDiscussion ? .discussionSlides : .slides
    }
}
