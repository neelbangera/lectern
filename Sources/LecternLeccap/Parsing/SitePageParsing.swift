import Foundation

/// A recording as a course site page lists it, before naming rules apply.
public struct SiteRecording: Sendable, Hashable {
    /// Leccap recording id.
    public var id: Int
    /// Title as Leccap has it.
    public var title: String
    /// When the session started.
    public var start: Date
    /// Leccap's `fileUnder` label, such as `Lecture - 001`, or nil when the page omits it.
    public var fileUnder: String?
    /// Recording key (`rk`) from the player URL.
    public var playerKey: String
    /// Whether Leccap has captions for it.
    public var hasCaptions: Bool

    /// Creates a raw recording.
    public init(
        id: Int,
        title: String,
        start: Date,
        fileUnder: String?,
        playerKey: String,
        hasCaptions: Bool
    ) {
        self.id = id
        self.title = title
        self.start = start
        self.fileUnder = fileUnder
        self.playerKey = playerKey
        self.hasCaptions = hasCaptions
    }
}

/// Parses a course site page: its `<title>` and the `var recordings = [...]` list it embeds.
public func parseSitePage(html: String) throws -> (title: String, recordings: [SiteRecording]) {
    guard let title = pageTitle(in: html) else {
        throw LeccapParseError.malformed("page title")
    }
    let decoder = JSONDecoder()
    let responses = try decoder.decode(
        [SiteRecordingResponse].self,
        from: Data(try recordingsJSON(in: html).utf8)
    )
    let recordings = try responses.map { response in
        guard let playerKey = response.url.components(separatedBy: "/").last,
              !playerKey.isEmpty
        else {
            throw LeccapParseError.malformed("recording URL")
        }
        return SiteRecording(
            id: response.id,
            title: response.title,
            start: Date(timeIntervalSince1970: response.timestamp),
            fileUnder: response.fileUnder,
            playerKey: playerKey,
            hasCaptions: response.captions
        )
    }
    return (title, recordings)
}

/// The trimmed text of the page's `<title>` element.
private func pageTitle(in html: String) -> String? {
    guard let open = html.range(of: "<title>"),
          let close = html.range(of: "</title>", range: open.upperBound..<html.endIndex)
    else { return nil }
    return html[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
}

/// The JSON array after `var recordings =`, matching brackets while skipping string contents.
private func recordingsJSON(in html: String) throws -> String {
    guard let declaration = html.range(of: "var recordings"),
          let open = html[declaration.upperBound...].firstIndex(of: "["),
          html[declaration.upperBound..<open].trimmingCharacters(in: .whitespaces) == "="
    else {
        throw LeccapParseError.missingRecordings
    }
    var depth = 0
    var inString = false
    var escaped = false
    var index = open
    while index < html.endIndex {
        let character = html[index]
        if inString {
            if escaped {
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if character == "\"" {
                inString = false
            }
        } else if character == "\"" {
            inString = true
        } else if character == "[" {
            depth += 1
        } else if character == "]" {
            depth -= 1
            if depth == 0 {
                return String(html[open...index])
            }
        }
        index = html.index(after: index)
    }
    throw LeccapParseError.malformed("recordings list")
}

/// One entry in the page's `recordings` array, with only the fields the parser reads.
private struct SiteRecordingResponse: Decodable {
    let id: Int
    let title: String
    let timestamp: TimeInterval
    let fileUnder: String?
    let url: String
    let captions: Bool
}
