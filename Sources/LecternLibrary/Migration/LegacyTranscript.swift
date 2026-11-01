import Foundation
import LecternCore

/// One transcript file from `lecture-transcripts`: body lines, then a trailing `---` front matter block.
struct LegacyTranscript {
    /// Front matter for the keys the migration checks: `course`, `term`, `lecture`, and `date`. Other keys, such as `source_url`, are never kept.
    private(set) var frontMatter: [String: String] = [:]
    /// Caption segments from `[mm:ss]` or `[h:mm:ss]` lines, in file order. Text on a line without a timestamp joins the segment before it.
    private(set) var segments: [TranscriptSegment] = []
    /// Words of the body, without timestamps or headings. A plain copy and its timestamped copy have the same words.
    private(set) var words: [String] = []
    /// Text lines before the first timestamp, which can't be placed in time.
    private(set) var untimedLines = 0

    /// Parses the text of one transcript file.
    init(text: String) {
        var lines = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        while lines.last?.isEmpty == true {
            lines.removeLast()
        }
        if lines.last == "---", let open = lines.dropLast().lastIndex(of: "---") {
            frontMatter = Self.values(in: lines[(open + 1)..<(lines.count - 1)])
            lines.removeSubrange(open...)
        }

        for line in lines where !line.isEmpty && !line.hasPrefix("## ") {
            if let match = line.wholeMatch(of: #/\[(\d+(?::\d{2}){1,2})\] ?(.*)/#) {
                segments.append(TranscriptSegment(start: Self.seconds(match.1), text: String(match.2), source: .leccap))
                words += Self.words(match.2)
            } else {
                if segments.isEmpty {
                    untimedLines += 1
                } else {
                    segments[segments.count - 1].text += " " + line
                }
                words += Self.words(line)
            }
        }
    }

    /// The `date` front matter as the course's local day at noon, or nil when it isn't a real calendar day.
    var date: Date? {
        guard let text = frontMatter["date"], let match = text.wholeMatch(of: #/(\d{4})-(\d{2})-(\d{2})/#),
              let year = Int(match.1), let month = Int(match.2), let day = Int(match.3) else {
            return nil
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = LibraryFormat.timeZone
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)),
              LibraryFormat.day(date) == text else {
            return nil
        }
        return date
    }

    /// Seconds for a clock such as `05:30` or `1:02:03`.
    static func seconds<S: StringProtocol>(_ clock: S) -> Double {
        clock.split(separator: ":").reduce(0) { total, part in total * 60 + (Double(part) ?? 0) }
    }

    /// The words in `text`, split on whitespace.
    private static func words<S: StringProtocol>(_ text: S) -> [String] {
        String(text).split(whereSeparator: { $0.isWhitespace }).map { String($0) }
    }

    /// `key: value` lines for the front matter keys the migration uses, with quotes removed from values.
    private static func values(in lines: ArraySlice<String>) -> [String: String] {
        let kept: Set<String> = ["course", "term", "lecture", "date"]
        var values: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces)
            guard kept.contains(key) else { continue }
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            values[key] = value.trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
        }
        return values
    }
}
