import LecternSlides

/// Lecture topics from slide decks, for recordings whose titles have none.
enum DeckTopics {
    /// Each lecture number's topic. The first deck covering a number wins.
    static func byLecture(_ decks: [SlideDeckRecord]) -> [Int: String] {
        var topics: [Int: String] = [:]
        for deck in decks {
            guard let lectures = deck.lectures, let topic = topic(of: deck) else { continue }
            for number in lectures where topics[number] == nil {
                topics[number] = topic
            }
        }
        return topics
    }

    /// A deck's topic: its first slide's title, or else its stem without the numbers.
    static func topic(of deck: SlideDeckRecord) -> String? {
        if let title = deck.topic?.trimmingCharacters(in: .whitespaces), !title.isEmpty {
            return title
        }
        let words = deck.stem.split(separator: "-").drop { $0.allSatisfy(\.isNumber) }
        return words.isEmpty ? nil : words.joined(separator: " ").capitalized
    }
}
