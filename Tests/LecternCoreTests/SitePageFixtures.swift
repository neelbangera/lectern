import Foundation
import Testing
@testable import LecternCore

/// Path of a file in `Tests/Fixtures`, found from this file's location.
func fixtureURL(_ name: String) -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures")
        .appendingPathComponent(name)
}

/// One entry of the `var recordings = [...]` script in a Leccap site page fixture.
private struct SitePageEntry: Decodable {
    let id: Int
    let title: String
    let timestamp: Int
    let fileUnder: String?
}

/// Reads a site page fixture's recordings as raw recordings, without the parsing card.
func sitePageRecordings(_ name: String) throws -> [RawRecording] {
    let html = try String(contentsOf: fixtureURL(name), encoding: .utf8)
    let start = try #require(html.range(of: "var recordings = "))
    let end = try #require(html.range(of: "];", range: start.upperBound..<html.endIndex))
    // Keep the array and drop the trailing semicolon.
    let json = String(html[start.upperBound..<end.upperBound].dropLast())
    let entries = try JSONDecoder().decode([SitePageEntry].self, from: Data(json.utf8))
    return entries.map {
        RawRecording(
            id: $0.id,
            title: $0.title,
            start: Date(timeIntervalSince1970: TimeInterval($0.timestamp)),
            fileUnder: $0.fileUnder
        )
    }
}
