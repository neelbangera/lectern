import Foundation
import LecternCore
import Testing
@testable import LecternLibrary

// Publisher tests push only to a bare repository in a temporary folder (PublishingTestSupport.swift). Waits go through FakeClock, so nothing sleeps in real time.

/// A lecture or discussion with made-up text, on 15 September 2030. `source: nil` leaves it without a transcript.
private func entry(
    _ kind: RecordingKind = .lecture,
    number: Int = 5,
    section: String? = nil,
    topic: String = "Graph Walks",
    source: TranscriptSource? = .leccap,
    course: Course = demoCourse()
) -> LibraryEntry {
    let transcript = source.map { engine in
        (0..<8).map { TranscriptSegment(start: Double($0) * 60, text: "Sample line \($0) about the topic.", source: engine) }
    } ?? []
    return LibraryEntry(
        course: course,
        kind: kind,
        number: number,
        section: section,
        topic: topic,
        date: detroit(2030, 9, 15),
        duration: 3_600,
        instructor: "Test Instructor",
        transcript: transcript
    )
}

/// Placeholder bytes for a slide deck or reading.
private let fakeFile = Data("fake contents\n".utf8)

@Test func commitsAndPushesOneBatchWithTheRightLayout() async throws {
    let fixture = try await PublishingFixture()
    let time = FakeClock(detroit(2030, 9, 15))
    let publisher = fixture.publisher(time: time)

    let task = await publisher.submit([
        .entry(entry()),
        .file(path: "fall-2030/demo101/slides/05-graph-walks.pdf", contents: fakeFile),
        .indexes(courses: [demoCourse()], entries: [entry()]),
    ])
    await time.waitForSleeps(1)
    time.allowSleep()
    await task.value

    #expect(time.sleeps == [30])
    #expect(try await fixture.remoteFiles() == [
        "README.md",
        "fall-2030/demo101/README.md",
        "fall-2030/demo101/lectures/05-graph-walks.md",
        "fall-2030/demo101/slides/05-graph-walks.pdf",
    ])
    #expect(try await fixture.remoteSubjects() == ["Add 4 library files"])
    #expect(try await fixture.remoteText("fall-2030/demo101/lectures/05-graph-walks.md").contains("date: 2030-09-15"))
    #expect(await publisher.lastError == nil)
}

@Test func waitsForTheQuietPeriodBeforeCommitting() async throws {
    let fixture = try await PublishingFixture()
    let time = FakeClock(detroit(2030, 9, 15))
    let publisher = fixture.publisher(time: time)

    let task = await publisher.submit([.entry(entry())])
    await time.waitForSleeps(1)
    #expect(try await fixture.remoteCommitCount() == 0)

    time.allowSleep()
    await task.value
    #expect(try await fixture.remoteCommitCount() == 1)
}

@Test func changesWithinTheDebouncePeriodShareOneCommit() async throws {
    let fixture = try await PublishingFixture()
    let time = FakeClock(detroit(2030, 9, 15))
    let publisher = fixture.publisher(time: time)

    let task = await publisher.submit([.entry(entry())])
    await publisher.submit([.file(path: "fall-2030/demo101/readings/syllabus.txt", contents: fakeFile)])
    await time.waitForSleeps(1)
    time.allowSleep()
    await task.value

    #expect(time.sleeps == [30])
    #expect(try await fixture.remoteSubjects() == ["Add 2 library files"])
}

@Test func changesAfterTheQuietPeriodStartANewCommit() async throws {
    let fixture = try await PublishingFixture()
    let time = FakeClock(detroit(2030, 9, 15))
    let publisher = fixture.publisher(time: time)

    let first = await publisher.submit([.entry(entry())])
    await time.waitForSleeps(1)
    time.allowSleep()
    await first.value

    let second = await publisher.submit([.entry(entry(number: 6, topic: "Next Steps"))])
    await time.waitForSleeps(2)
    time.allowSleep()
    await second.value

    #expect(try await fixture.remoteSubjects() == [
        "Add fall-2030/demo101/lectures/06-next-steps.md",
        "Add fall-2030/demo101/lectures/05-graph-walks.md",
    ])
}

@Test func skipsTemporaryTranscriptsAndHiddenDiscussions() async throws {
    let fixture = try await PublishingFixture()
    let time = FakeClock(detroit(2030, 9, 15))
    let publisher = fixture.publisher(time: time)
    var course = demoCourse()
    course.discussionChoice = .section("013")

    let task = await publisher.submit([
        .entry(entry(course: course)),
        .entry(entry(number: 6, topic: "Draft Topic", source: .parakeet, course: course)),
        .entry(entry(number: 7, topic: "Pending Topic", source: nil, course: course)),
        .entry(entry(.discussion, number: 1, section: "012", topic: "Hidden Section", course: course)),
        .entry(entry(.discussion, number: 1, section: "013", topic: "Warm Up", course: course)),
        .indexes(courses: [course], entries: [
            entry(course: course),
            entry(number: 6, topic: "Draft Topic", source: .parakeet, course: course),
            entry(number: 7, topic: "Pending Topic", source: nil, course: course),
            entry(.discussion, number: 1, section: "012", topic: "Hidden Section", course: course),
            entry(.discussion, number: 1, section: "013", topic: "Warm Up", course: course),
        ]),
    ])
    await time.waitForSleeps(1)
    time.allowSleep()
    await task.value

    #expect(try await fixture.remoteFiles() == [
        "README.md",
        "fall-2030/demo101/README.md",
        "fall-2030/demo101/discussions/013/01-warm-up.md",
        "fall-2030/demo101/lectures/05-graph-walks.md",
    ])
    let index = try await fixture.remoteText("fall-2030/demo101/README.md")
    #expect(index.contains("Warm Up"))
    #expect(!index.contains("Draft Topic"))
    #expect(!index.contains("Pending Topic"))
    #expect(!index.contains("Hidden Section"))
}

@Test(arguments: [DiscussionChoice.all, .none, .section("013")])
func discussionChoiceDecidesWhetherASectionIsPublished(choice: DiscussionChoice) async throws {
    let fixture = try await PublishingFixture()
    let time = FakeClock(detroit(2030, 9, 15))
    let publisher = fixture.publisher(time: time)
    var course = demoCourse()
    course.discussionChoice = choice
    let discussion = entry(.discussion, number: 1, section: "013", topic: "Warm Up", course: course)

    let task = await publisher.submit([
        .entry(discussion),
        .indexes(courses: [course], entries: [discussion]),
    ])
    await time.waitForSleeps(1)
    time.allowSleep()
    await task.value

    let published = try await fixture.remoteFiles().contains("fall-2030/demo101/discussions/013/01-warm-up.md")
    #expect(published == (choice != .none))
}

@Test func renamesWithGitMove() async throws {
    let fixture = try await PublishingFixture()
    let time = FakeClock(detroit(2030, 9, 15))
    let publisher = fixture.publisher(time: time)

    let first = await publisher.submit([.entry(entry(topic: "Old Name"))])
    await time.waitForSleeps(1)
    time.allowSleep()
    await first.value

    let second = await publisher.submit([
        .entry(entry(topic: "New Name"), renamedFrom: "fall-2030/demo101/lectures/05-old-name.md"),
    ])
    await time.waitForSleeps(2)
    time.allowSleep()
    await second.value

    #expect(try await fixture.remoteFiles() == ["fall-2030/demo101/lectures/05-new-name.md"])
    #expect(try await fixture.remoteSubjects() == [
        "Rename fall-2030/demo101/lectures/05-old-name.md to fall-2030/demo101/lectures/05-new-name.md",
        "Add fall-2030/demo101/lectures/05-old-name.md",
    ])
}

@Test func renamesAndPublishesVocabularyInOneBatch() async throws {
    let fixture = try await PublishingFixture()
    let time = FakeClock(detroit(2030, 9, 15))
    let publisher = fixture.publisher(time: time)

    let first = await publisher.submit([.entry(entry(topic: "Old Name"))])
    await time.waitForSleeps(1)
    time.allowSleep()
    await first.value

    let second = await publisher.submit([
        .entry(entry(topic: "New Name"), renamedFrom: "fall-2030/demo101/lectures/05-old-name.md"),
        .file(path: "fall-2030/demo101/context/glossary.txt", contents: fakeFile),
        .file(path: "fall-2030/demo101/context/corrections.tsv", contents: Data("# heard\tcorrect\n".utf8)),
    ])
    await time.waitForSleeps(2)
    time.allowSleep()
    await second.value

    #expect(try await fixture.remoteFiles() == [
        "fall-2030/demo101/context/corrections.tsv",
        "fall-2030/demo101/context/glossary.txt",
        "fall-2030/demo101/lectures/05-new-name.md",
    ])
    #expect(try await fixture.remoteCommitCount() == 2)
}

@Test func retriesThePushWhileOffline() async throws {
    let fixture = try await PublishingFixture()
    let time = FakeClock(detroit(2030, 9, 15))
    let publisher = fixture.publisher(time: time, retryDelays: [60])
    try fixture.takeRemoteOffline()

    let task = await publisher.submit([.entry(entry())])
    await time.waitForSleeps(1)
    time.allowSleep()
    // The commit is made, and the first push fails. The retry waits 60 seconds.
    await time.waitForSleeps(2)
    #expect(time.sleeps == [30, 60])

    try fixture.bringRemoteOnline()
    time.allowSleep()
    await task.value

    #expect(try await fixture.remoteFiles() == ["fall-2030/demo101/lectures/05-graph-walks.md"])
    #expect(await publisher.lastError == nil)
}

@Test func keepsTheCommitAndPushesOnALaterSubmit() async throws {
    let fixture = try await PublishingFixture()
    let time = FakeClock(detroit(2030, 9, 15))
    let publisher = fixture.publisher(time: time, retryDelays: [60])
    try fixture.takeRemoteOffline()

    let task = await publisher.submit([.entry(entry())])
    await time.waitForSleeps(1)
    time.allowSleep()
    await time.waitForSleeps(2)
    time.allowSleep()
    // The last retry fails too, so the task ends with the commit kept locally.
    await task.value

    #expect(await publisher.lastError != nil)
    #expect(try await fixture.localSubjects().count == 1)

    try fixture.bringRemoteOnline()
    let retry = await publisher.submit()
    await time.waitForSleeps(3)
    time.allowSleep()
    await retry.value

    #expect(try await fixture.remoteFiles() == ["fall-2030/demo101/lectures/05-graph-walks.md"])
    #expect(await publisher.lastError == nil)
}

@Test func writesOnlyPathsInsideTheLibrary() async throws {
    let fixture = try await PublishingFixture()
    let time = FakeClock(detroit(2030, 9, 15))
    let publisher = fixture.publisher(time: time)

    let task = await publisher.submit([
        .file(path: "../escape.md", contents: fakeFile),
        .file(path: "/absolute.md", contents: fakeFile),
        .file(path: ".git/config", contents: fakeFile),
        .file(path: "fall-2030/demo101/readings/.hidden.txt", contents: fakeFile),
        .file(path: "fall-2030/demo101/readings/lecture.mp4", contents: fakeFile),
        .file(path: "fall-2030/demo101/lectures/06-typed.md", contents: fakeFile),
        .file(path: "fall-2030/demo101/discussions/012/01-typed.md", contents: fakeFile),
        .file(path: "fall-2030/demo101/readings/syllabus.txt", contents: fakeFile),
    ])
    await time.waitForSleeps(1)
    time.allowSleep()
    await task.value

    #expect(try await fixture.remoteFiles() == ["fall-2030/demo101/readings/syllabus.txt"])
    #expect(!FileManager.default.fileExists(atPath: fixture.root.appending(path: "escape.md").path))
}

@Test func skipsCommitsThatChangeNothing() async throws {
    let fixture = try await PublishingFixture()
    let time = FakeClock(detroit(2030, 9, 15))
    let publisher = fixture.publisher(time: time)
    let syllabus = LibraryChange.file(path: "fall-2030/demo101/readings/syllabus.txt", contents: fakeFile)

    let first = await publisher.submit([syllabus])
    await time.waitForSleeps(1)
    time.allowSleep()
    await first.value

    let second = await publisher.submit([syllabus])
    await time.waitForSleeps(2)
    time.allowSleep()
    await second.value

    #expect(try await fixture.remoteCommitCount() == 1)
    #expect(await publisher.lastError == nil)
}
