import LecternCore

/// Cuts looping phrases to one copy. A port of `drop_repeats` in transcription/fix_transcript.py.
public enum RepeatFilter {
    /// Longest phrase, in words, that is checked for a loop.
    private static let maxPhrase = 12

    /// Cuts loops across segments. Returns the segments with words left, and a change line per cut.
    public static func apply(
        to segments: [TranscriptSegment]
    ) -> (segments: [TranscriptSegment], changes: [String]) {
        let words = segments.indices.flatMap { row in
            splitWords(segments[row].text).map { (row: row, text: $0) }
        }
        let keys = words.map { key($0.text) }
        var keep = Array(repeating: true, count: words.count)
        var changes: [String] = []
        // Each change line also goes on the segment where its loop starts, for review.
        var notes = Array(repeating: [String](), count: segments.count)
        var i = 0
        while i < words.count {
            guard let run = repeatRun(at: i, in: keys) else {
                i += 1
                continue
            }
            let end = i + run.count * run.size
            for k in (i + run.size)..<end {
                keep[k] = false
            }
            let stamp = clock(segments[words[i].row].start)
            let phrase = words[i..<i + run.size].map(\.text).joined(separator: " ")
            let line = "[\(stamp)] repeat x\(run.count) cut to one: \(phrase)"
            changes.append(line)
            notes[words[i].row].append(line)
            i = end
        }
        var kept = Array(repeating: [String](), count: segments.count)
        for (index, word) in words.enumerated() where keep[index] {
            kept[word.row].append(word.text)
        }
        let cleaned = segments.indices.compactMap { row -> TranscriptSegment? in
            guard !kept[row].isEmpty else { return nil }
            var segment = segments[row]
            segment.text = kept[row].joined(separator: " ")
            segment.changes += notes[row]
            return segment
        }
        return (cleaned, changes)
    }

    /// The longest phrase starting at `start` that loops enough to cut, with its size in words and
    /// how many copies come in a row. Three or more words need three copies; one or two need five.
    private static func repeatRun(at start: Int, in keys: [String]) -> (size: Int, count: Int)? {
        for size in stride(from: maxPhrase, through: 1, by: -1) where start + size <= keys.count {
            let phrase = keys[start..<start + size]
            // A word with no letters or digits (a lone dash) can't be part of a loop.
            guard phrase.allSatisfy({ !$0.isEmpty }) else { continue }
            var count = 1
            while start + (count + 1) * size <= keys.count,
                  keys[(start + count * size)..<(start + (count + 1) * size)] == phrase {
                count += 1
            }
            if count >= (size >= 3 ? 3 : 5) {
                return (size, count)
            }
        }
        return nil
    }

    /// A word as the repeat check compares it: lowercase, with only a-z, 0-9, and apostrophes kept.
    private static func key(_ word: String) -> String {
        let kept = word.lowercased().unicodeScalars.filter {
            ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "'"
        }
        return String(kept)
    }

    /// Words split as Python's `str.split()` splits them, including on U+001C to U+001F.
    private static func splitWords(_ text: String) -> [String] {
        text.unicodeScalars
            .split { $0.properties.isWhitespace || (0x1C...0x1F).contains($0.value) }
            .map { String(String.UnicodeScalarView($0)) }
    }

    /// Seconds as `mm:ss`, or `h:mm:ss` from one hour on, the style of the transcript rows.
    private static func clock(_ seconds: Double) -> String {
        let total = seconds.isFinite ? max(0, Int(seconds)) : 0
        let hours = total / 3600
        let minutes = pad(total % 3600 / 60)
        let secs = pad(total % 60)
        return hours > 0 ? "\(hours):\(minutes):\(secs)" : "\(minutes):\(secs)"
    }

    /// Number with a leading zero below ten, such as `05`.
    private static func pad(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }
}
