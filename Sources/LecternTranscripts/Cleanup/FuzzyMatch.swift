/// Fuzzy matching as rapidfuzz gives it for fix_transcript.py: `fuzz.ratio` and `process.extractOne`.
enum FuzzyMatch {
    /// rapidfuzz's `fuzz.ratio`, 0 to 100, from the longest common subsequence: "examplesen" against "exampleson" is 90.
    static func ratio(_ a: String, _ b: String) -> Double {
        let left = Array(a.unicodeScalars)
        let right = Array(b.unicodeScalars)
        let total = left.count + right.count
        guard total > 0 else { return 100 }
        let distance = total - 2 * longestCommonSubsequence(left, right)
        return (1.0 - Double(distance) / Double(total)) * 100.0
    }

    /// rapidfuzz's `process.extractOne`: the choice with the highest ratio at or above `cutoff`. A tie goes to the earlier choice.
    static func bestMatch(for query: String, in choices: [String], cutoff: Double) -> (index: Int, score: Double)? {
        var best: (index: Int, score: Double)?
        for (index, choice) in choices.enumerated() {
            let score = ratio(query, choice)
            if score >= cutoff, score > (best?.score ?? -Double.infinity) {
                best = (index, score)
            }
        }
        return best
    }

    private static func longestCommonSubsequence(_ left: [Unicode.Scalar], _ right: [Unicode.Scalar]) -> Int {
        var previous = Array(repeating: 0, count: right.count + 1)
        for a in left {
            var current = [0]
            for (j, b) in right.enumerated() {
                current.append(a == b ? previous[j] + 1 : max(previous[j + 1], current[j]))
            }
            previous = current
        }
        return previous[right.count]
    }
}
