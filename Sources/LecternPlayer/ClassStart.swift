import Foundation
import LecternCore

/// How long a run of three segments may span, in seconds, for speech to count as steady.
private let steadyWindow = 60.0

/// Seconds into a recording where the class proper starts. That is the start of the first run of three segments, within 60 s, whose texts differ from each other and from the line just before the run. A repeated filler such as "Okay." never counts. Nil when that run starts within the first minute, or when no run does.
func classStart(in segments: [TranscriptSegment]) -> Double? {
    guard segments.count >= 3 else { return nil }
    for index in 0...(segments.count - 3) {
        let first = segments[index]
        guard segments[index + 2].start - first.start <= steadyWindow else { continue }
        let run = (0..<3).map { comparableText(segments[index + $0].text) }
        guard Set(run).count == 3 else { continue }
        if index > 0, comparableText(segments[index - 1].text) == run[0] { continue }
        return first.start > steadyWindow ? first.start : nil
    }
    return nil
}

/// Where "Skip to start" seeks, or nil when it isn't offered. It's offered only for an unstarted recording (no saved position at or past `WatchHistory.startedAfter`) while the playhead is still before the class start.
func skipToStartTarget(in segments: [TranscriptSegment], at time: Double, savedPosition: Double?) -> Double? {
    if let savedPosition, savedPosition >= WatchHistory.startedAfter { return nil }
    guard let start = classStart(in: segments), time < start else { return nil }
    return start
}

/// The text lowercased, with punctuation and spacing reduced to single spaces, so "Okay." and "okay" compare equal.
private func comparableText(_ text: String) -> String {
    text.lowercased()
        .components(separatedBy: CharacterSet.alphanumerics.inverted)
        .filter { !$0.isEmpty }
        .joined(separator: " ")
}
