/// How the slides spell each term: the state that context.py keeps in its SURFACE globals.
struct SurfaceForms {
    private var midLine: [String: Spellings] = [:]
    private var lineStart: [String: Spellings] = [:]

    /// Notes one spelling of `key`. A spelling at the start of a line only counts as a fallback.
    mutating func record(_ key: String, spelling: String, atLineStart: Bool) {
        if atLineStart {
            lineStart[key, default: Spellings()].add(spelling)
        } else {
            midLine[key, default: Spellings()].add(spelling)
        }
    }

    /// The way the slides most often write `term`, e.g. "Java" or "conceptual schema".
    func display(_ term: String) -> String {
        if let best = midLine[term]?.mostCommon {
            return best
        }
        guard let best = lineStart[term]?.mostCommon else {
            return term
        }
        // A word capitalized only at line starts is bullet style: "Relational" becomes "relational".
        let rest = String(best.dropFirst())
        if best.lowercased() != best && !best.contains(" ") {
            return rest.lowercased() != rest ? best : term
        }
        return best
    }
}

/// The spellings of one key, counted in the order first seen, so a tie goes to the earliest spelling.
private struct Spellings {
    private var counts: [String: Int] = [:]
    private var order: [String] = []

    mutating func add(_ spelling: String) {
        if counts[spelling] == nil {
            order.append(spelling)
        }
        counts[spelling, default: 0] += 1
    }

    /// The spelling seen most often, or the first one seen when counts tie.
    var mostCommon: String? {
        var best: (spelling: String, count: Int)?
        for spelling in order {
            let count = counts[spelling, default: 0]
            if count > (best?.count ?? 0) {
                best = (spelling, count)
            }
        }
        return best?.spelling
    }
}
