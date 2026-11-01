import Foundation
import Testing
@testable import LecternTranscripts

@Suite("Fuzzy matching")
struct FuzzyMatchTests {
    @Test func ratioMatchesRapidfuzzOnTheFixturePairs() throws {
        var mismatches: [String] = []
        for row in try cleanupFixtureRows("fuzzy-ratio.tsv") {
            let expected = try #require(Double(row[2]))
            let got = FuzzyMatch.ratio(row[0], row[1])
            if got != expected {
                mismatches.append("\"\(row[0])\" / \"\(row[1])\": Swift \(got), rapidfuzz \(expected)")
            }
        }
        #expect(mismatches.isEmpty, "\(mismatches)")
    }

    @Test func cutoffKeepsAScoreExactlyAtIt() {
        // rapidfuzz scores these 85.0, and extractOne with score_cutoff=85 keeps them.
        let match = FuzzyMatch.bestMatch(
            for: "abcdefghijklmnopqrst",
            in: ["zbcdyfghijklmnopqrsx"],
            cutoff: 85
        )
        #expect(match?.index == 0)
        #expect(match?.score == 85.0)
    }

    @Test func cutoffDropsAScoreBelowIt() {
        // rapidfuzz scores these 80.0, below the cutoff, so extractOne returns None.
        #expect(FuzzyMatch.bestMatch(for: "abcdefghijklmnopqrst", in: ["ubcdvfghiwklmnopqrsx"], cutoff: 85) == nil)
    }

    @Test func tieGoesToTheEarlierChoice() {
        // rapidfuzz gives both choices 80.0 and returns the one listed first, whichever order they come in.
        #expect(FuzzyMatch.bestMatch(for: "abcdg", in: ["abcdf", "abcde"], cutoff: 70)?.index == 0)
        #expect(FuzzyMatch.bestMatch(for: "abcdg", in: ["abcde", "abcdf"], cutoff: 70)?.index == 0)
    }
}
