import Foundation

/// Pure naming rules for a course's recordings (plan §3, rules 1–6), ported from the extension's `identity-derivation.ts`.
public enum RecordingNaming {
    /// Names every recording of one course. Output keeps the input order.
    ///
    /// `deckTopics` maps lecture numbers to slide-deck topics, `renames` maps recording ids to
    /// owner display names, and `timeZone` sets the dates in subtitles.
    public static func name(
        courseCode: String,
        term: String,
        recordings: [RawRecording],
        deckTopics: [Int: String] = [:],
        renames: [Int: String] = [:],
        timeZone: TimeZone = .current
    ) -> [NamedRecording] {
        let parsed = recordings.map { parse($0, courseCode: courseCode) }
        let numbers = numbersByID(parsed.filter { !$0.isJunk })
        let courseKey = courseSlug(code: courseCode)
        let termKey = termSlug(term: term)

        return parsed.map { recording in
            let raw = recording.raw
            guard !recording.isJunk else {
                return NamedRecording(id: raw.id, kind: recording.kind, section: recording.section, isJunk: true)
            }
            let isLecture = recording.kind == .lecture
            let day = dayLabel(raw.start, in: timeZone)
            let details: [String?] = isLecture
                ? [day, recording.instructor]
                : [day, recording.section.map { "Section \($0)" }]
            guard let number = numbers[raw.id] else {
                // An extra such as a review session: named by its title, with no number and no library file.
                let topic = recording.topic ?? "Untitled"
                return NamedRecording(
                    id: raw.id,
                    kind: recording.kind,
                    section: recording.section,
                    topic: topic,
                    instructor: recording.instructor,
                    displayName: renames[raw.id] ?? "\(courseCode) · \(topic)",
                    subtitle: details.compactMap { $0 }.joined(separator: " · ")
                )
            }
            let label = isLecture ? "Lecture" : "Discussion"
            let deckTopic = isLecture ? deckTopics[number] : nil
            let topic = recording.topic ?? deckTopic ?? "Untitled"
            let libraryID: String? = isLecture
                ? "\(courseKey)/\(termKey)/lecture/\(padded(number, 3))"
                : recording.section.map { "\(courseKey)/\(termKey)/discussion/\($0)/\(padded(number, 2))" }
            return NamedRecording(
                id: raw.id,
                kind: recording.kind,
                section: recording.section,
                number: number,
                topic: topic,
                instructor: recording.instructor,
                displayName: renames[raw.id] ?? "\(courseCode) · \(label) \(padded(number, 2)) · \(topic)",
                subtitle: details.compactMap { $0 }.joined(separator: " · "),
                libraryID: libraryID
            )
        }
    }

    /// Library slug for a course code, such as `demo301` for `DEMO 301`.
    public static func courseSlug(code: String) -> String {
        code.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// Library slug for a term, such as `fall-2026` for `Fall 2026`.
    public static func termSlug(term: String) -> String {
        collapsed(term).lowercased().replacingOccurrences(of: " ", with: "-")
    }

    /// A recording after its kind, section, junk flag, and title parts are read.
    private struct ParsedRecording {
        let raw: RawRecording
        let kind: RecordingKind
        let section: String?
        let isJunk: Bool
        /// Number the title gives (`05 Joins`, `Lecture 5`, `Discussion 3`), if any.
        let titleNumber: Int?
        /// Whether the title is Leccap's placeholder (`Lecture recorded on 9/17/2026`), which is renamed later.
        let isPlaceholder: Bool
        let topic: String?
        let instructor: String?
    }

    /// Junk titles contain one of these, in any case.
    private static let junkMarkers = ["disregard", "empty lecture", "empty discussion"]

    /// Reads kind, section, junk flag, and title parts from one raw recording.
    private static func parse(_ raw: RawRecording, courseCode: String) -> ParsedRecording {
        let title = collapsed(raw.title)
        let fileUnder = parseFileUnder(raw.fileUnder, courseCode: courseCode)
        let parts = parseTitle(title)
        let lowered = title.lowercased()
        return ParsedRecording(
            raw: raw,
            kind: fileUnder.kind ?? titleKind(title) ?? .lecture,
            section: fileUnder.section,
            isJunk: junkMarkers.contains { lowered.contains($0) },
            titleNumber: parts.number,
            isPlaceholder: title.prefixMatch(of: /(?i)(lecture|discussion)\s+recorded\s+on\s/) != nil,
            topic: parts.topic,
            instructor: parts.instructor
        )
    }

    /// Kind and three-digit section from `fileUnder`: `Lecture - 001`, `Discussion - 021`, or `TEST 202 011`.
    ///
    /// A section-only label has no kind word, so 001–009 are lectures and 010 and up are discussions.
    private static func parseFileUnder(
        _ fileUnder: String?, courseCode: String
    ) -> (kind: RecordingKind?, section: String?) {
        guard let fileUnder else { return (nil, nil) }
        let text = collapsed(fileUnder)
        if let match = text.wholeMatch(of: /(?i)(lecture|discussion)\s*-\s*(\d{3})/) {
            return (kind(named: match.1), String(match.2))
        }
        let prefix = collapsed(courseCode) + " "
        guard text.count > prefix.count, text.prefix(prefix.count).lowercased() == prefix.lowercased() else {
            return (nil, nil)
        }
        let section = String(text.dropFirst(prefix.count))
        guard section.wholeMatch(of: /\d{3}/) != nil, let number = Int(section) else { return (nil, nil) }
        return (number < 10 ? .lecture : .discussion, section)
    }

    /// The kind word that starts a title, such as `Discussion 1`.
    private static func titleKind(_ title: String) -> RecordingKind? {
        title.prefixMatch(of: /(?i)(lecture|discussion)\b/).map { kind(named: $0.1) }
    }

    /// Maps a `Lecture` or `Discussion` word to its kind.
    private static func kind(named word: Substring) -> RecordingKind {
        word.lowercased() == "discussion" ? .discussion : .lecture
    }

    /// Splits a title into its number, topic, and trailing `, Instructor`.
    ///
    /// The number is a leading one (`05 Joins`) or follows the kind word (`Lecture 5`, `Discussion: 3`). A title without a number is all topic, except Leccap's placeholder `Lecture recorded on 9/17/2026`, which has none.
    private static func parseTitle(_ title: String) -> (number: Int?, topic: String?, instructor: String?) {
        let match = title.prefixMatch(of: /(\d{1,3})(?:\s+|$)/).map { ($0.range, $0.1) }
            ?? title.prefixMatch(of: /(?i)(?:lecture|discussion)\s*:?\s*(\d{1,3})\b/).map { ($0.range, $0.1) }
        guard let (range, digits) = match else {
            if title.prefixMatch(of: /(?i)(lecture|discussion)\s+recorded\s+on\s/) != nil {
                return (nil, nil, nil)
            }
            let parts = topicAndInstructor(title)
            return (nil, parts.topic, parts.instructor)
        }
        let parts = topicAndInstructor(String(title[range.upperBound...]))
        return (Int(digits), parts.topic, parts.instructor)
    }

    /// Splits title text after its number into a topic and a trailing `, Instructor`.
    private static func topicAndInstructor(_ text: String) -> (topic: String?, instructor: String?) {
        let separators = CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",:;-\u{2013}\u{2014}\u{2022}"))
        let rest = text.trimmingCharacters(in: separators)
        guard let comma = rest.lastIndex(of: ",") else {
            return (rest.isEmpty ? nil : rest, nil)
        }
        let topic = String(rest[..<comma]).trimmingCharacters(in: separators)
        let name = String(rest[rest.index(after: comma)...]).trimmingCharacters(in: separators)
        return (topic.isEmpty ? nil : topic, name.isEmpty ? nil : name)
    }

    /// Lecture and discussion numbers by recording id, for the non-junk recordings. Extras get none.
    ///
    /// Lectures form one sequence and each discussion section its own.
    private static func numbersByID(_ recordings: [ParsedRecording]) -> [Int: Int] {
        var numbers: [Int: Int] = [:]
        let discussions = Dictionary(grouping: recordings.filter { $0.kind == .discussion }, by: \.section)
        for sequence in [recordings.filter { $0.kind == .lecture }] + Array(discussions.values) {
            number(sequence, into: &numbers)
        }
        return numbers
    }

    /// Numbers one sequence in date order.
    ///
    /// A title number wins; a placeholder title takes the number after the previous one. When some title in the sequence has a number, a titled recording without one (such as `Midterm Review Session`) is an extra and gets no number, so it can't take a real lecture's number. When no title has a number, every recording counts up in date order.
    private static func number(_ sequence: [ParsedRecording], into numbers: inout [Int: Int]) {
        let titlesNumbered = sequence.contains { $0.titleNumber != nil }
        var next = 1
        for recording in sequence.sorted(by: isEarlier) {
            if let number = recording.titleNumber {
                numbers[recording.raw.id] = number
                next = number + 1
            } else if recording.isPlaceholder || !titlesNumbered {
                numbers[recording.raw.id] = next
                next += 1
            }
        }
    }

    /// Orders recordings by start time, then by id, so ties are stable.
    private static func isEarlier(_ a: ParsedRecording, _ b: ParsedRecording) -> Bool {
        (a.raw.start, a.raw.id) < (b.raw.start, b.raw.id)
    }

    /// Weekday, month, and day in the course's time zone, such as `Tue Sep 15`.
    private static func dayLabel(_ date: Date, in timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.weekday, .month, .day], from: date)
        let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "\(weekdays[(parts.weekday ?? 1) - 1]) \(months[(parts.month ?? 1) - 1]) \(parts.day ?? 0)"
    }

    /// Trims a string and collapses each run of whitespace to one space.
    private static func collapsed(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Zero-pads a number to at least `width` digits.
    private static func padded(_ number: Int, _ width: Int) -> String {
        let digits = String(number)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }
}
