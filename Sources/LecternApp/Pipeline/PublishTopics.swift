import Foundation

/// Topics for published transcripts from a course's `context/topics.tsv`, for recordings whose titles have none.
///
/// Each line is a recording id, a tab, and a topic. The topic `-` keeps the recording out of the repository, such as one where the room was recorded without a lecture. Other lines, such as `#` comments, are skipped.
struct PublishTopics: Equatable {
    /// Topics by recording id.
    private(set) var byRecording: [Int: String] = [:]
    /// Recordings to keep out of the repository.
    private(set) var withheld: Set<Int> = []

    /// Reads `topics.tsv` in a course's context folder. Without the file there are no topics.
    init(folder: URL) {
        self.init(text: (try? String(contentsOf: folder.appending(path: "topics.tsv"), encoding: .utf8)) ?? "")
    }

    init(text: String) {
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "\t", maxSplits: 1)
            guard parts.count == 2, let id = Int(parts[0].trimmingCharacters(in: .whitespaces)) else { continue }
            let topic = parts[1].trimmingCharacters(in: .whitespaces)
            if topic == "-" {
                withheld.insert(id)
            } else if !topic.isEmpty {
                byRecording[id] = topic
            }
        }
    }
}
