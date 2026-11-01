import Foundation

/// English word frequencies from the bundled wordfreq list, on wordfreq's Zipf scale.
public enum WordFrequency {
    /// Loads the bundled list and returns wordfreq's `zipf_frequency(word, "en")`. Unknown words and values below 2.0 read as 0.
    public static func englishZipf() throws -> (String) -> Double {
        guard let url = resourceBundle.url(forResource: "en-zipf", withExtension: "tsv") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let table = try parse(String(contentsOf: url, encoding: .utf8))
        return { zipf(of: $0, in: table) }
    }

    /// The target's resources: inside `Lectern.app/Contents/Resources` when built with `tools/build-app.sh`, else SwiftPM's. `Bundle.module` alone looks beside the app and crashes if the build folder is gone.
    private static var resourceBundle: Bundle {
        Bundle.main.url(forResource: "Lectern_LecternTranscripts", withExtension: "bundle").flatMap(Bundle.init(url:))
            ?? .module
    }

    /// Reads "word<TAB>zipf" rows, skipping "#" comment lines.
    static func parse(_ text: String) throws -> [String: Double] {
        var table: [String: Double] = [:]
        for line in text.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
            let columns = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard columns.count == 2, let zipf = Double(columns[1]) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            table[String(columns[0])] = zipf
        }
        return table
    }

    /// wordfreq's `zipf_frequency`: each token's frequency, combined as wordfreq combines them, then rounded the same way.
    static func zipf(of text: String, in table: [String: Double]) -> Double {
        let tokens = tokenize(text)
        guard !tokens.isEmpty else { return 0 }
        var oneOverFreq = 0.0
        for token in tokens {
            let smashed = smashNumbers(token)
            guard let zipf = table[smashed] else { return 0 }
            var freq = pow(10, zipf) / 1e9
            if smashed != token {
                freq *= digitFrequency(token)
            }
            oneOverFreq += 1 / freq
        }
        return zipfValue(of: 1 / oneOverFreq)
    }

    /// The last steps of wordfreq: the frequency to three significant figures, then its Zipf value to two decimals.
    static func zipfValue(of freq: Double) -> Double {
        let unrounded = max(freq, pow(10, 0) / 1e9)
        let leadingZeroes = Int(floor(-(log(unrounded) / log(10))))
        let rounded = decimal(unrounded, leadingZeroes + 3)
        return decimal(log(rounded) / log(10) + 9, 2)
    }

    /// Python's `round(value, digits)`: the exact binary value rounded to the nearest decimal.
    static func decimal(_ value: Double, _ digits: Int) -> Double {
        Double(String(format: "%.\(digits)f", value)) ?? value
    }

    /// wordfreq's lossy tokenizer for English: runs of letters and digits, joined across an apostrophe, period, colon, comma, or semicolon where the rules allow.
    static func tokenize(_ text: String) -> [String] {
        // Casefolding turns ß into ss, and curly apostrophes read as straight ones, as the lossy tokenizer makes them.
        let folded = text.lowercased().replacingOccurrences(of: "ß", with: "ss")
        let scalars = folded.unicodeScalars.map { $0 == "\u{2019}" ? "'" : $0 }
        var tokens: [String] = []
        var token = ""
        for index in scalars.indices {
            let scalar = scalars[index]
            let hasNext = index + 1 < scalars.count
            // A one- or two-letter start before an apostrophe and a vowel is a French particle ("y'all" is "y" and "all").
            let particle = scalar == "'" && token.unicodeScalars.count <= 2 && hasNext
                && initialVowels.contains(scalars[index + 1])
            let continuesToken = !token.isEmpty && hasNext && !particle
                && joins(scalars[index - 1], scalar, scalars[index + 1])
            if isWordCharacter(scalar) || continuesToken {
                token.unicodeScalars.append(scalar)
            } else if !token.isEmpty {
                tokens.append(token)
                token = ""
            }
        }
        if !token.isEmpty {
            tokens.append(token)
        }
        return tokens
    }

    /// The lowercase vowels, with "h", that wordfreq's French-particle rule looks for after the apostrophe.
    static let initialVowels = Set("aehiouyáéíóúàèìòùâêîôûåïöœ".unicodeScalars)

    /// Whether a joiner between two characters keeps them in one token, by the letter and digit rules of Unicode word boundaries.
    static func joins(_ before: Unicode.Scalar, _ joiner: Unicode.Scalar, _ after: Unicode.Scalar) -> Bool {
        let letters = isLetter(before) && isLetter(after)
        let digits = isDigit(before) && isDigit(after)
        switch joiner {
        case "'", ".": return letters || digits
        case ":": return letters
        case ",", ";": return digits
        default: return false
        }
    }

    /// A letter, digit, combining mark, or underscore.
    static func isWordCharacter(_ scalar: Unicode.Scalar) -> Bool {
        let properties = scalar.properties
        return properties.isAlphabetic
            || properties.numericType != nil
            || scalar == "_"
            || [.nonspacingMark, .spacingMark, .enclosingMark].contains(properties.generalCategory)
    }

    static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.numericType == .decimal
    }

    static func isLetter(_ scalar: Unicode.Scalar) -> Bool {
        isWordCharacter(scalar) && !isDigit(scalar)
    }

    /// The end of the run `\d[\d.,]+` that starts at `start`, or nil when there's no such run there.
    static func digitRunEnd(_ scalars: [Unicode.Scalar], from start: Int) -> Int? {
        guard isDigit(scalars[start]) else { return nil }
        var end = start + 1
        while end < scalars.count, isDigit(scalars[end]) || scalars[end] == "." || scalars[end] == "," {
            end += 1
        }
        return end - start >= 2 ? end : nil
    }

    /// wordfreq's `smash_numbers`: each digit in a digit run becomes 0, and periods and commas stay.
    static func smashNumbers(_ token: String) -> String {
        let scalars = Array(token.unicodeScalars)
        var out = ""
        var index = 0
        while index < scalars.count {
            guard let end = digitRunEnd(scalars, from: index) else {
                out.unicodeScalars.append(scalars[index])
                index += 1
                continue
            }
            for scalar in scalars[index..<end] {
                out.unicodeScalars.append(isDigit(scalar) ? "0" : scalar)
            }
            index = end
        }
        return out
    }

    /// wordfreq's `digit_freq`: the estimated frequency of the digit runs in a token, by year or by leading digit.
    static func digitFrequency(_ token: String) -> Double {
        let scalars = Array(token.unicodeScalars)
        var frequency = 1.0
        var index = 0
        while index < scalars.count {
            guard let end = digitRunEnd(scalars, from: index) else {
                index += 1
                continue
            }
            var position = index
            while position < end {
                guard isDigit(scalars[position]) else {
                    position += 1
                    continue
                }
                var runEnd = position
                while runEnd < end, isDigit(scalars[runEnd]) {
                    runEnd += 1
                }
                let run = String(String.UnicodeScalarView(scalars[position..<runEnd]))
                frequency *= run.count == 4 ? yearFrequency(run) : benfordFrequency(run)
                position = runEnd
            }
            index = end
        }
        return frequency
    }

    /// The leading digits' shares from Benford's law, as wordfreq estimates them.
    static let leadingDigitFrequencies: [Double] = [0.009, 0.300, 0.175, 0.124, 0.096, 0.078, 0.066, 0.057, 0.050, 0.045]

    /// wordfreq's `benford_freq`: the leading digit's share, divided by ten for each further digit.
    static func benfordFrequency(_ digits: String) -> Double {
        let leading = Int(digits.unicodeScalars.first?.properties.numericValue ?? 0)
        var divisor = 1.0
        for _ in 1..<digits.unicodeScalars.count {
            divisor *= 10
        }
        return leadingDigitFrequencies[leading] / divisor
    }

    /// wordfreq's `year_freq`: how often a four-digit token is a year, plus its Benford share.
    static func yearFrequency(_ digits: String) -> Double {
        let year = Int(digits) ?? 0
        let logFrequency: Double
        if year <= 2019 {
            logFrequency = -1.9185 - 0.0083 * Double(2019 - year)
        } else if year <= 2039 {
            logFrequency = -1.9185
        } else {
            logFrequency = -1.9185 - 0.2 * Double(year - 2039)
        }
        return pow(10, logFrequency) + 0.1 * benfordFrequency(digits)
    }
}
