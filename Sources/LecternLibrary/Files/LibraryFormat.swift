import Foundation

/// Text helpers shared by the library generators: days, clocks, YAML values, and table cells.
enum LibraryFormat {
    /// Time zone of the courses, so a lecture keeps its local date wherever the Mac is.
    static var timeZone: TimeZone {
        TimeZone(identifier: "America/Detroit") ?? .current
    }

    /// Local calendar day, such as `2030-09-15`.
    static func day(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(pad(parts.year ?? 0, width: 4))-\(pad(parts.month ?? 0))-\(pad(parts.day ?? 0))"
    }

    /// Seconds as `mm:ss`, or `h:mm:ss` from one hour on.
    static func clock(_ seconds: Double) -> String {
        let total = seconds.isFinite ? max(0, Int(seconds)) : 0
        let hours = total / 3600
        let minutes = pad(total % 3600 / 60)
        let secs = pad(total % 60)
        return hours > 0 ? "\(hours):\(minutes):\(secs)" : "\(minutes):\(secs)"
    }

    /// Number padded with zeros to `width` digits, such as `05`.
    static func pad(_ value: Int, width: Int = 2) -> String {
        let digits = String(value)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }

    /// Text on one line, with each run of whitespace collapsed to a single space.
    static func inline(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// YAML value: plain when that is unambiguous, otherwise double-quoted.
    static func yaml(_ value: String) -> String {
        let text = inline(value)
        let plainCharacters = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 ,.()&/+_-")
        let words: Set<String> = ["true", "false", "yes", "no", "on", "off", "null", "y", "n"]
        let isPlain = !text.isEmpty
            && text.allSatisfy { plainCharacters.contains($0) }
            && text.first != "-"
            && Double(text) == nil
            && !words.contains(text.lowercased())
        if isPlain { return text }
        let escaped = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    /// Markdown table cell: one line, with pipes escaped.
    static func cell(_ text: String) -> String {
        inline(text).replacingOccurrences(of: "|", with: "\\|")
    }
}
