import Foundation

extension CleanupContext {
    /// fix_transcript.py's `correct`: applies corrections.tsv, then swaps near-miss spellings for course terms. Returns the new text and its change lines.
    func correct(_ row: String, stamp: String) -> (text: String, changes: [String]) {
        var text = row
        var changes: [String] = []
        for correction in corrections where text.contains(correction.regex) {
            changes.append("[\(stamp)] corrections.tsv: \(correction.pattern) -> \(correction.replacement)")
            text = text.replacing(correction.regex, with: correction.replacement)
        }

        let scalars = Array(text.unicodeScalars)
        let words = Self.wordRanges(in: scalars)
        var out = String.UnicodeScalarView()
        var position = 0
        var i = 0
        while i < words.count {
            var replaced = false
            for n in [3, 2, 1] where i + n <= words.count {
                let start = words[i].lowerBound
                let end = words[i + n - 1].upperBound
                let raw = String(String.UnicodeScalarView(scalars[start..<end]))
                let key = collapsedKey(raw)
                if key.count < Self.minTermLength || termByKey[key] != nil
                    || raw.contains(where: { ".,;:?!".contains($0) }) {
                    continue
                }
                let spanWords = words[i..<i + n].map {
                    String(String.UnicodeScalarView(scalars[$0])).lowercased()
                }
                if n > 1, [spanWords[0], spanWords[n - 1]].contains(where: { zipf($0) >= Self.functionZipf }) {
                    continue
                }
                if n == 1, zipf(spanWords[0]) >= Self.nonwordZipf {
                    continue
                }
                if spanWords.allSatisfy({ zipf($0) >= Self.everydayZipf }) {
                    continue
                }
                guard let match = FuzzyMatch.bestMatch(for: key, in: keys, cutoff: Self.cutoffPercent) else {
                    continue
                }
                let candidate = keys[match.index]
                // A term that only contains the span, or sits inside it, is not a misspelling of it.
                if key.contains(candidate) || candidate.contains(key) {
                    continue
                }
                guard let term = termByKey[candidate], acceptable(spanWords, term) else {
                    continue
                }
                changes.append("[\(stamp)] \(raw) -> \(term)")
                out.append(contentsOf: scalars[position..<start])
                out.append(contentsOf: term.unicodeScalars)
                position = end
                i += n
                replaced = true
                break
            }
            if !replaced {
                i += 1
            }
        }
        out.append(contentsOf: scalars[position...])
        return (String(out), changes)
    }

    /// fix_transcript.py's `acceptable`: several words may only merge into one name or product, and a real word is never swapped for another real word.
    func acceptable(_ words: [String], _ term: String) -> Bool {
        let termWords = term.split(whereSeparator: \.isWhitespace)
        if termWords.count < words.count {
            return termWords.count == 1 && term.first?.isUppercase == true
        }
        if termWords.count == words.count {
            let swaps = zip(words, termWords)
                .map { (word: $0, term: $1.lowercased()) }
                .filter { $0.word != $0.term }
            return !swaps.allSatisfy { zipf($0.word) >= Self.nonwordZipf && zipf($0.term) >= Self.nonwordZipf }
        }
        return false
    }

    /// Ranges of the words in fix_transcript.py's WORD pattern: an ASCII letter or digit, then more of those, apostrophes, pluses, or hyphens.
    static func wordRanges(in scalars: [Unicode.Scalar]) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var index = 0
        while index < scalars.count {
            guard isASCIIAlphanumeric(scalars[index]) else {
                index += 1
                continue
            }
            var end = index + 1
            while end < scalars.count, isASCIIAlphanumeric(scalars[end]) || "'+-".unicodeScalars.contains(scalars[end]) {
                end += 1
            }
            ranges.append(index..<end)
            index = end
        }
        return ranges
    }

    private static func isASCIIAlphanumeric(_ scalar: Unicode.Scalar) -> Bool {
        ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar) || ("0"..."9").contains(scalar)
    }
}
