import Foundation
import LecternCore
import Testing
@testable import LecternTranscripts

/// A file in Tests/Fixtures, found from this file's location.
private func fixture(_ name: String) throws -> String {
    try String(
        contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "Fixtures")
            .appending(path: name),
        encoding: .utf8
    )
}

/// Segments from `[mm:ss] text` rows, the format fix_transcript.py reads. Other lines are skipped.
private func segments(fromRows text: String) -> [TranscriptSegment] {
    text.split(whereSeparator: \.isNewline).compactMap { line in
        guard let match = line.wholeMatch(of: #/\[((?:\d+:)?\d+:\d+)\]\s*(.*)/#) else {
            return nil
        }
        let (_, stamp, body) = match.output
        let seconds = stamp.split(separator: ":").reduce(0) { $0 * 60 + (Int($1) ?? 0) }
        return TranscriptSegment(start: Double(seconds), text: String(body), source: .leccap)
    }
}

@Test func loopRemovalsMatchThePythonChangeList() throws {
    let result = RepeatFilter.apply(to: segments(fromRows: try fixture("leccap-transcript.md")))
    let python = try fixture("leccap-transcript.changes.txt")
        .split(whereSeparator: \.isNewline)
        .map(String.init)
        .filter { $0.contains("] repeat x") }
    #expect(python.count == 2)
    #expect(result.changes == python)
}

@Test func fixtureDropsOnlyTheLoopCopies() throws {
    let rows = segments(fromRows: try fixture("leccap-transcript.md"))
    let cleaned = RepeatFilter.apply(to: rows).segments
    // 02:19 is the second copy of the 4-copy loop. 02:53 to 02:57 are the extra "Okay." rows.
    let dropped: Set<Double> = [139, 173, 174, 175, 176, 177]
    #expect(cleaned.map(\.start) == rows.map(\.start).filter { !dropped.contains($0) })

    let texts = cleaned.map(\.text)
    #expect(texts.contains("So the thing to remember is,"))
    #expect(texts.contains("Okay."))
    #expect(texts.contains("I- I think the picture on the board will help here."))
    #expect(texts.contains("We try, we try again with the next bucket. That's linear probing."))
    #expect(texts.contains("That's the idea, that's the idea, and it's simple to build."))
    #expect(texts.contains("No, no, no, no, that's the wrong picture. Let's redraw it."))
}
