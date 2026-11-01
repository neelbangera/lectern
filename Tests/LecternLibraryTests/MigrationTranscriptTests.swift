import Foundation
import Testing
@testable import LecternLibrary

@Test func timestampedLinesBecomeSegmentsAndWrappedTextJoinsThem() {
    let transcript = LegacyTranscript(text: """
    ## Timestamped transcript

    [00:05] Hello there.
    [1:02:03] Later words
    and a wrapped line.

    ---
    course: 'DEMO 101'
    term: '2030-fall'
    lecture: 2
    date: '2030-09-03'
    source_url: 'https://recordings.example.invalid/fake'
    ---
    """)
    #expect(transcript.segments.map(\.start) == [5, 3723])
    #expect(transcript.segments[1].text == "Later words and a wrapped line.")
    #expect(transcript.words.count == 8)
    #expect(transcript.untimedLines == 0)
    #expect(transcript.frontMatter["lecture"] == "2")
    #expect(transcript.frontMatter["source_url"] == nil)
}

@Test func plainAndTimestampedCopiesShareWords() {
    let plain = LegacyTranscript(text: "## Transcript\n\nHello there.\nLater words and a wrapped line.\n\n---\nlecture: 2\n---\n")
    let timed = LegacyTranscript(text: "## Timestamped transcript\n\n[00:05] Hello there.\n[00:09] Later words\nand a wrapped line.\n")
    #expect(plain.words == timed.words)
}

@Test func datesAreRealDaysInTheCourseTimeZone() {
    #expect(LegacyTranscript(text: "---\ndate: '2030-09-03'\n---\n").date.map(LibraryFormat.day) == "2030-09-03")
    #expect(LegacyTranscript(text: "---\ndate: '2030-02-30'\n---\n").date == nil)
    #expect(LegacyTranscript(text: "no front matter\n").date == nil)
}

@Test func textBeforeTheFirstTimestampIsCounted() {
    let transcript = LegacyTranscript(text: "[00:00] Starts timed.\n---\n")
    #expect(transcript.untimedLines == 0)
    let untimed = LegacyTranscript(text: "Words first.\n[00:00] Then timed.\n")
    #expect(untimed.untimedLines == 1)
    #expect(untimed.segments.count == 1)
}
