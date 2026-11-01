import Foundation

/// The term rules from context.py: which tokens, phrases, and names count as vocabulary.
struct TermRules {
    /// English Zipf frequency of a lowercase word, 0 when unknown.
    let zipfFrequency: (String) -> Double

    /// Words that look technical in slides but are slide furniture.
    static let stop: Set<String> = [
        "cont", "eecs", "e.g", "i.e", "etc", "slide", "page", "summary",
        "example", "examples", "knowledge", "check", "question", "questions",
    ]
    /// Acronyms kept even though they are common words in everyday text.
    static let keptAcronyms: Set<String> = ["SQL", "ER", "DB", "ID", "IO", "OS"]
    /// Zipf frequency above which a plain lowercase word is everyday, not distinctive.
    static let everydayZipf = 4.2
    /// Zipf frequency below which an all-caps word is a rare acronym.
    static let rareAcronymZipf = 4.5
    /// Zipf frequency above which a word is too common to start or end a phrase.
    static let phraseEdgeZipf = 5.6

    private static let bulletCharacters = CharacterSet(charactersIn: " •▪✧-–|\t")

    /// An all-caps word of 2 to 8 characters (an optional plural "s") that is rare or kept.
    func isAcronym(_ tok: String) -> Bool {
        guard tok.wholeMatch(of: #/[A-Z][A-Z0-9+]{1,7}s?/#) != nil else {
            return false
        }
        return zipfFrequency(tok.lowercased()) < Self.rareAcronymZipf || Self.keptAcronyms.contains(tok)
    }

    /// A word with an underscore, a lowercase-then-uppercase hump like "deptId", or a trailing "+".
    func isCode(_ tok: String) -> Bool {
        tok.contains("_") || tok.contains(#/[a-z][A-Z]/#) || tok.hasSuffix("+")
    }

    /// A lowercase word of 3 or more letters, not slide furniture, that is rarer than everyday English.
    func isDistinctive(_ word: String) -> Bool {
        let w = word.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "'"))
        guard w.count >= 3, !Self.stop.contains(w) else {
            return false
        }
        return zipfFrequency(w) < Self.everydayZipf
    }

    func isTerm(_ tok: String) -> Bool {
        isAcronym(tok) || isCode(tok) || isDistinctive(tok)
    }

    /// The lines context.py reads: trimmed, not blank, not only digits or punctuation, and not the course code.
    func cleanLines(_ text: String, courseCode: String) -> [String] {
        text.split(whereSeparator: \.isNewline).compactMap { (raw) -> String? in
            let line = String(raw).trimmingCharacters(in: Self.bulletCharacters)
            if line.isEmpty || line.wholeMatch(of: #/\d+|[.\W]+/#) != nil || line.lowercased() == courseCode.lowercased() {
                return nil
            }
            return line
        }
    }

    /// Counts the candidate terms in one deck's text, as context.py's terms_in does.
    func terms(in text: String, courseCode: String, surfaces: inout SurfaceForms) -> [String: Int] {
        var found: [String: Int] = [:]
        for line in cleanLines(text, courseCode: courseCode) {
            // A schema signature such as "Students(sid:string, ...)" is not vocabulary.
            if line.contains(#/\w+:\s*(string|integer|int|real|char)/#) {
                continue
            }
            let toks = tokens(in: line)
            for (i, t) in toks.enumerated() where !Self.stop.contains(t.lowercased()) {
                if isAcronym(t) || isCode(t) {
                    found[t, default: 0] += 1
                } else if isDistinctive(t) {
                    found[t.lowercased(), default: 0] += 1
                    surfaces.record(t.lowercased(), spelling: t, atLineStart: i == 0)
                }
            }
            // Phrases never span commas, colons, parentheses, or slashes, so lists and schemas don't make fake phrases.
            for part in line.split(whereSeparator: { ",:;()[]=/".contains($0) }) {
                for (phrase, count) in phrases(tokens(in: String(part)), surfaces: &surfaces) {
                    found[phrase, default: 0] += count
                }
            }
        }
        return found
    }

    /// Counts the 2- and 3-word phrases that contain a term word, as context.py's phrases does.
    private func phrases(_ toks: [String], surfaces: inout SurfaceForms) -> [String: Int] {
        var out: [String: Int] = [:]
        let low = toks.map { $0.lowercased() }
        for n in 2...3 {
            for i in 0..<max(0, toks.count - n + 1) {
                let window = i..<(i + n)
                if [low[i], low[i + n - 1]].contains(where: { zipfFrequency($0) > Self.phraseEdgeZipf }) {
                    continue
                }
                if low[window].contains(where: { Self.stop.contains($0) }) {
                    continue
                }
                let grams = toks[window]
                guard grams.contains(where: { isTerm($0) }) else {
                    continue
                }
                let key = low[window].joined(separator: " ")
                out[key, default: 0] += 1
                surfaces.record(key, spelling: grams.joined(separator: " "), atLineStart: i == 0)
            }
        }
        return out
    }

    /// Capitalized multi-word names in one deck's text, one entry per occurrence.
    func names(in text: String, courseCode: String) -> [String] {
        cleanLines(text, courseCode: courseCode).flatMap { line in
            line.matches(of: #/\b([A-Z][a-z]+(?:\s+[A-Z][a-z]+)+)/#).map { String($0.output.1) }
        }
    }

    /// Word-like tokens, as context.py's TOKEN pattern finds them.
    private func tokens(in text: String) -> [String] {
        text.matches(of: #/[A-Za-z][A-Za-z0-9_+\-']*[A-Za-z0-9+]|[A-Za-z]/#).map { String($0.output) }
    }
}
