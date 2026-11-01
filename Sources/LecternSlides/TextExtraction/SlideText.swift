/// A slide deck as Markdown, plus the title line that deck naming uses.
public struct SlideText: Equatable, Sendable {
    /// One `## Slide N` section per page; a blank page is a heading with no body.
    public let markdown: String
    /// The first line of slide 1, or nil when slide 1 has no text.
    public let title: String?

    /// Builds the Markdown from one string per page, in page order.
    init(pageTexts: [String]) {
        let bodies = pageTexts.map(Self.normalize)
        let sections = bodies.enumerated().map { index, body in
            let heading = "## Slide \(index + 1)"
            return body.isEmpty ? heading : "\(heading)\n\n\(body)"
        }
        markdown = sections.isEmpty ? "" : sections.joined(separator: "\n\n") + "\n"

        let firstBody = bodies.first ?? ""
        title = firstBody.isEmpty ? nil : String(firstBody.prefix { $0 != "\n" })
    }

    /// Trims each line, keeps at most one blank line in a row, and drops blank lines at the ends.
    private static func normalize(_ text: String) -> String {
        var lines: [String] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty && (lines.last?.isEmpty ?? true) {
                continue
            }
            lines.append(line)
        }
        while lines.last?.isEmpty == true {
            lines.removeLast()
        }
        return lines.joined(separator: "\n")
    }
}
