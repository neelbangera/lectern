import Foundation

/// Builds a course's vocabulary from slide Markdown: a Swift port of `transcription/context.py`.
public struct VocabularyBuilder {
    private let zipfFrequency: (String) -> Double

    /// Takes the English Zipf frequency of a lowercase word (0 when unknown), as wordfreq's `zipf_frequency(word, "en")` gives it.
    public init(zipfFrequency: @escaping (String) -> Double) {
        self.zipfFrequency = zipfFrequency
    }

    /// Ranks the terms, phrases, and names in `decks`, reading them in the order given.
    public func build(decks: [SlideDeck], courseCode: String) -> Vocabulary {
        let rules = TermRules(zipfFrequency: zipfFrequency)
        var surfaces = SurfaceForms()
        var courseTerms: [String: Int] = [:]
        var decksPerTerm: [String: Int] = [:]
        var courseNames: [String: Int] = [:]
        var perLecture: [Int: [String: Int]] = [:]
        var allText = ""

        for deck in decks {
            let text = Self.pageText(deck.markdown)
            allText += text + "\n"
            let found = rules.terms(in: text, courseCode: courseCode, surfaces: &surfaces)
            courseTerms.merge(found, uniquingKeysWith: +)
            for term in found.keys {
                decksPerTerm[term, default: 0] += 1
            }
            for name in rules.names(in: text, courseCode: courseCode) {
                courseNames[name, default: 0] += 1
            }
            for lecture in Self.lectureNumbers(in: deck.name) {
                perLecture[lecture, default: [:]].merge(found, uniquingKeysWith: +)
            }
        }

        // Course glossary: terms seen at least twice, ranked by spread across decks, then by count.
        let glossary = courseTerms.filter { $0.value >= 2 }.keys.sorted { a, b in
            let (decksA, decksB) = (decksPerTerm[a, default: 0], decksPerTerm[b, default: 0])
            if decksA != decksB {
                return decksA > decksB
            }
            let (countA, countB) = (courseTerms[a, default: 0], courseTerms[b, default: 0])
            if countA != countB {
                return countA > countB
            }
            return a < b
        }

        var lectures: [Int: [String]] = [:]
        for (lecture, counts) in perLecture {
            // A phrase needs two mentions in the lecture; a single word needs one.
            let kept = counts.filter { !$0.key.contains(" ") || $0.value >= 2 }
            lectures[lecture] = Self.withoutOverlap(Self.rank(kept).map(surfaces.display))
        }

        // A name is a heading, not a person, when one of its words also appears in lowercase prose.
        let prose = allText.replacing(#/\S+@\S+|\S+\.(?:io|com|edu|org)\S*/#, with: " ")
        let lowercaseWords = Set(prose.matches(of: #/\b[a-z][a-z]+\b/#).map { String($0.output) })
        let names = Self.rank(courseNames).filter { name in
            !name.split(whereSeparator: \.isWhitespace).contains { lowercaseWords.contains($0.lowercased()) }
        }

        return Vocabulary(glossary: glossary.map(surfaces.display), lectures: lectures, names: names)
    }

    /// The course code for a folder slug, e.g. "eecs484" becomes "EECS 484".
    public static func courseCode(forSlug slug: String) -> String {
        slug.replacing(#/([a-z]+)(\d+)/#) { "\($0.output.1) \($0.output.2)" }.uppercased()
    }

    /// A deck's text as context.py reads it: "## Slide N" headings dropped and curly single quotes straightened.
    static func pageText(_ markdown: String) -> String {
        markdown.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .filter { $0.wholeMatch(of: #/## Slide \d+/#) == nil }
            .joined(separator: "\n")
            .replacing("\u{2019}", with: "'")
            .replacing("\u{2018}", with: "'")
    }

    /// The lecture numbers a deck covers, from its "NNN-" or "NNN-NNN-" file name prefix.
    static func lectureNumbers(in name: String) -> [Int] {
        guard let match = name.prefixMatch(of: #/(\d{3})(?:-(\d{3}))?-/#), let first = Int(match.output.1) else {
            return []
        }
        let last = match.output.2.flatMap { Int($0) } ?? first
        return Array(stride(from: first, through: last, by: 1))
    }

    /// Sorts by count, then by word count (longer first), then alphabetically, as context.py's rank does.
    static func rank(_ counts: [String: Int]) -> [String] {
        counts.sorted { a, b in
            if a.value != b.value {
                return a.value > b.value
            }
            let (wordsA, wordsB) = (wordCount(a.key), wordCount(b.key))
            if wordsA != wordsB {
                return wordsA > wordsB
            }
            return a.key < b.key
        }.map(\.key)
    }

    /// Drops a term whose words all appeared in earlier terms, e.g. "schemas" after "schema".
    static func withoutOverlap(_ terms: [String]) -> [String] {
        var seen: Set<String> = []
        var kept: [String] = []
        for term in terms {
            let words = Set(term.split(whereSeparator: \.isWhitespace).map { word -> String in
                var stem = word.lowercased()
                while stem.hasSuffix("s") {
                    stem.removeLast()
                }
                return stem
            })
            if words.isSubset(of: seen) {
                continue
            }
            seen.formUnion(words)
            kept.append(term)
        }
        return kept
    }

    private static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).count
    }
}
