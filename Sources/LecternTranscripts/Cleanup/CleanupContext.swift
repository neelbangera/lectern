import Foundation

/// A course's terms and owner corrections for the vocabulary check, read from a context folder the way `load_terms` in fix_transcript.py reads them.
public struct CleanupContext {
    /// Collapsed term keys in first-seen order, which is the order the vocabulary check searches them.
    let keys: [String]
    /// The term to write for each collapsed key.
    let termByKey: [String: String]
    /// The whole-word replacements from corrections.tsv, in file order.
    let corrections: [Correction]
    /// English Zipf frequency lookup, as wordfreq's `zipf_frequency(word, "en")` gives it.
    let zipf: (String) -> Double

    /// Thresholds from fix_transcript.py.
    static let cutoffPercent = 85.0
    static let minTermLength = 5
    static let nonwordZipf = 2.0
    static let everydayZipf = 3.5
    static let functionZipf = 5.5
    static let rareZipf = 2.5

    /// Reads `glossary.txt` and `names.txt`, `lectures/NNN.txt` for `lecture` when it exists, and `corrections.tsv` when it exists.
    public init(folder: URL, lecture: Int, zipfFrequency: @escaping (String) -> Double) throws {
        let glossary = try Self.lines(in: folder.appending(path: "glossary.txt"))
        let names = try Self.lines(in: folder.appending(path: "names.txt"))
        let lectureNumber = String(repeating: "0", count: max(0, 3 - String(lecture).count)) + String(lecture)
        let lectureFile = folder.appending(path: "lectures").appending(path: "\(lectureNumber).txt")
        var terms = FileManager.default.fileExists(atPath: lectureFile.path)
            ? try Self.lines(in: lectureFile)
            : []
        // Instructors mention other lectures' topics, so rare single-word glossary terms are added too.
        terms += names.prefix(80)
        terms += glossary.filter { !$0.contains(" ") && zipfFrequency($0.lowercased()) < Self.rareZipf }

        var keys: [String] = []
        var termByKey: [String: String] = [:]
        for term in terms {
            let key = collapsedKey(term)
            if key.count >= Self.minTermLength, termByKey[key] == nil {
                termByKey[key] = term
                keys.append(key)
            }
        }

        let tsv = folder.appending(path: "corrections.tsv")
        var corrections: [Correction] = []
        if FileManager.default.fileExists(atPath: tsv.path) {
            for line in try Self.lines(in: tsv) where line.contains("\t") && !line.hasPrefix("#") {
                let columns = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
                let pattern = "\\b" + pythonEscape(String(columns[0])) + "\\b"
                corrections.append(Correction(
                    pattern: pattern,
                    regex: try Regex(pattern).ignoresCase(),
                    replacement: String(columns[1])
                ))
            }
        }

        self.keys = keys
        self.termByKey = termByKey
        self.corrections = corrections
        self.zipf = zipfFrequency
    }

    /// Lines of a UTF-8 file, as Python's `splitlines()` gives them.
    private static func lines(in file: URL) throws -> [String] {
        var lines = try String(contentsOf: file, encoding: .utf8)
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map(String.init)
        if lines.last == "" {
            lines.removeLast()
        }
        return lines
    }
}

/// A corrections.tsv row: a whole-word, case-insensitive match and its replacement.
struct Correction {
    /// The pattern as fix_transcript.py writes it in its change lines, with `re.escape` applied.
    let pattern: String
    let regex: Regex<AnyRegexOutput>
    /// Written in place of each match, literally.
    let replacement: String
}

/// fix_transcript.py's `collapse`: lowercase, "+" read as "plus", then only a-z and 0-9 kept.
func collapsedKey(_ text: String) -> String {
    let lowered = text.lowercased().replacingOccurrences(of: "+", with: "plus")
    let kept = lowered.unicodeScalars.filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) }
    return String(String.UnicodeScalarView(kept))
}

/// Python's `re.escape`: a backslash before each character that a pattern reads as special, space and tab included.
func pythonEscape(_ text: String) -> String {
    let special = Set("()[]{}?*+-|^$\\.&~# \t\n\r\u{0B}\u{0C}".unicodeScalars)
    var escaped = ""
    for scalar in text.unicodeScalars {
        if special.contains(scalar) {
            escaped.unicodeScalars.append("\\")
        }
        escaped.unicodeScalars.append(scalar)
    }
    return escaped
}
