import LecternCore
import Testing
@testable import LecternLibrary

@Test func lectureFileMatchesGoldenText() {
    let entry = LibraryEntry(
        course: demoCourse(),
        kind: .lecture,
        number: 5,
        topic: "Graph Walks: BFS and DFS",
        date: detroit(2030, 9, 15, hour: 13),
        duration: 4978.4,
        instructor: "Sam Example",
        slidesPath: "fall-2030/demo101/slides/05-graph-walks.pdf",
        slideTextPath: "fall-2030/demo101/slides/05-graph-walks.md",
        transcript: [
            TranscriptSegment(start: 0, text: "Welcome back.", source: .leccap),
            TranscriptSegment(start: 12.7, text: "Today we cover   graph\nwalks.", source: .leccap, changes: ["Fixed a name"]),
            TranscriptSegment(start: 20, text: "   ", source: .leccap),
            TranscriptSegment(start: 3725.2, text: "Wrap up.", source: .leccap),
        ]
    )
    let expected = """
    ---
    course: DEMO 101
    term: Fall 2030
    kind: lecture
    number: 5
    topic: "Graph Walks: BFS and DFS"
    date: 2030-09-15
    instructor: Sam Example
    duration: "1:22:58"
    slides: ../slides/05-graph-walks.pdf
    slide_text: ../slides/05-graph-walks.md
    transcript_source: leccap + lectern fixes
    ---

    # DEMO 101 · Lecture 05 · Graph Walks: BFS and DFS

    ## Transcript

    [00:00] Welcome back.
    [00:12] Today we cover graph walks.
    [1:02:05] Wrap up.

    """
    #expect(entry.path == "fall-2030/demo101/lectures/05-graph-walks-bfs-and-dfs.md")
    #expect(entry.title == "DEMO 101 · Lecture 05 · Graph Walks: BFS and DFS")
    #expect(entry.markdown == expected)
}

@Test func discussionFileMatchesGoldenText() {
    let entry = LibraryEntry(
        course: demoCourse(),
        kind: .discussion,
        number: 1,
        section: "012",
        topic: "Warm-Up",
        date: detroit(2030, 9, 13, hour: 10),
        duration: 3000,
        transcript: [TranscriptSegment(start: 0, text: "Hello.", source: .leccap)]
    )
    let expected = """
    ---
    course: DEMO 101
    term: Fall 2030
    kind: discussion
    number: 1
    topic: Warm-Up
    date: 2030-09-13
    duration: "50:00"
    transcript_source: leccap
    ---

    # DEMO 101 · Discussion 01 · Warm-Up

    ## Transcript

    [00:00] Hello.

    """
    #expect(entry.path == "fall-2030/demo101/discussions/012/01-warm-up.md")
    #expect(entry.markdown == expected)
}

@Test func untitledLectureWithoutTranscriptKeepsEmptyTranscriptSection() {
    let entry = LibraryEntry(
        course: demoCourse(),
        kind: .lecture,
        number: 6,
        topic: nil,
        date: detroit(2030, 9, 17, hour: 13),
        duration: 0
    )
    let expected = """
    ---
    course: DEMO 101
    term: Fall 2030
    kind: lecture
    number: 6
    topic: Untitled
    date: 2030-09-17
    duration: "00:00"
    transcript_source: leccap
    ---

    # DEMO 101 · Lecture 06 · Untitled

    ## Transcript

    """
    #expect(entry.path == "fall-2030/demo101/lectures/06-untitled.md")
    #expect(entry.markdown == expected)
}

@Test func missingSectionAndBlankTopicUseFallbackPaths() {
    let discussion = LibraryEntry(
        course: demoCourse(),
        kind: .discussion,
        number: 2,
        topic: " ",
        date: detroit(2030, 9, 17),
        duration: 0
    )
    #expect(discussion.path == "fall-2030/demo101/discussions/unsorted/02-untitled.md")
}
