import Foundation
import LecternCore
import LecternLeccap
import LecternLibrary
import LecternSlides
import LecternWorker
import Synchronization
import Testing
@testable import LecternApp

@Suite("Pipeline jobs")
struct PipelineWorkTests {
    @Test("Only kept recordings without a final transcript get work, and the next step depends on what is cached")
    func pendingWork() throws {
        let harness = try PipelineHarness()
        let database = harness.database
        try database.upsertRecordings([
            pipelineRecording(id: 1, title: "01 Uncached", day: 2),
            pipelineRecording(id: 2, title: "02 Cached with captions", day: 3),
            pipelineRecording(id: 3, title: "03 Cached without captions", day: 4),
            pipelineRecording(id: 4, title: "04 Already final", day: 5),
            pipelineRecording(id: 5, title: "DISREGARD -- Empty Lecture", day: 6, isJunk: true),
            pipelineRecording(id: 6, title: "05 Hidden", day: 7, isHidden: true),
            pipelineRecording(id: 7, title: "1 Mine", day: 8, fileUnder: "Discussion - 011", kind: .discussion, section: "011"),
            pipelineRecording(id: 8, title: "1 Other section", day: 8, fileUnder: "Discussion - 012", kind: .discussion, section: "012"),
        ])
        let ready = try parseProduct(appFixture("product.json"))
        let pending = try parseProduct(appFixture("product-captions-pending.json"))
        try database.cachePlaybackInfo(ready, recordingID: 2)
        try database.cachePlaybackInfo(pending, recordingID: 3)
        try database.saveTranscript([TranscriptSegment(start: 0, text: "Done.", source: .leccap)], state: .final, recordingID: 4)

        let jobs = try harness.work.pendingWork()

        #expect(Set(jobs) == [
            .resolve(recordingID: 1), .finalize(recordingID: 2), .fetchAudio(recordingID: 3), .resolve(recordingID: 7),
        ])
    }

    @Test("A fresh lecture gets a temporary transcript, then the final one replaces it when captions arrive")
    func temporaryThenFinal() async throws {
        let harness = try PipelineHarness()
        try harness.database.upsertRecordings([pipelineRecording(id: 1, title: "01 Fresh Lecture", day: 9)])

        let ran = try await harness.runAll(.resolve(recordingID: 1))
        #expect(ran == [.resolve(recordingID: 1), .fetchAudio(recordingID: 1), .transcribe(recordingID: 1)])
        #expect(try harness.database.recording(id: 1)?.transcriptState == .temporary)
        #expect(try harness.database.transcript(recordingID: 1)?.allSatisfy { $0.source == .parakeet } == true)
        let audio = harness.folder.appending(path: "audio/demo101/1.m4a")
        #expect(FileManager.default.fileExists(atPath: audio.path))

        // Still pending: the check asks again and changes nothing.
        #expect(try await harness.work.run(.checkCaptions, publisher: nil).isEmpty)

        harness.leccap.answer(try appFixture("product.json"))
        let afterCheck = try await harness.runAll(.checkCaptions)
        #expect(afterCheck == [.checkCaptions, .finalize(recordingID: 1), .publish])
        #expect(try harness.database.recording(id: 1)?.transcriptState == .final)
        let final = try #require(try harness.database.transcript(recordingID: 1))
        #expect(!final.isEmpty && final.allSatisfy { $0.source == .leccap })

        // A late temporary transcript never replaces the final one.
        _ = try await harness.work.run(.transcribe(recordingID: 1), publisher: nil)
        #expect(try harness.database.recording(id: 1)?.transcriptState == .final)
        #expect(try harness.database.transcript(recordingID: 1) == final)
    }

    @Test("Captions are only checked for recent recordings")
    func captionWindow() async throws {
        let harness = try PipelineHarness(now: septemberDate(day: 30))
        try harness.database.upsertRecordings([pipelineRecording(id: 1, title: "01 Old Lecture", day: 1)])
        try harness.database.cachePlaybackInfo(try parseProduct(appFixture("product-captions-pending.json")), recordingID: 1)

        _ = try await harness.work.run(.checkCaptions, publisher: nil)

        #expect(harness.leccap.requests == 0)
    }

    @Test("Recordings past two days old have their captions checked every six hours, newer ones every time")
    func captionBackoff() async throws {
        var clock = septemberDate(day: 10)
        let now = Mutex(clock)
        let harness = try PipelineHarness(now: clock)
        var work = harness.work
        work.now = { now.withLock { $0 } }
        try harness.database.upsertRecordings([
            pipelineRecording(id: 1, title: "01 Older Lecture", day: 5),
            pipelineRecording(id: 2, title: "02 Fresh Lecture", day: 9),
        ])
        let pending = try parseProduct(appFixture("product-captions-pending.json"))
        try harness.database.cachePlaybackInfo(pending, recordingID: 1)
        try harness.database.cachePlaybackInfo(pending, recordingID: 2)
        harness.leccap.answer(try appFixture("product-captions-pending.json"))

        _ = try await work.run(.checkCaptions, publisher: nil)
        #expect(harness.leccap.requests == 2)

        clock.addTimeInterval(30 * 60)
        now.withLock { $0 = clock }
        _ = try await work.run(.checkCaptions, publisher: nil)
        #expect(harness.leccap.requests == 3)

        clock.addTimeInterval(6 * 3_600)
        now.withLock { $0 = clock }
        _ = try await work.run(.checkCaptions, publisher: nil)
        #expect(harness.leccap.requests == 5)
    }

    @Test("An Okta page from the product API is a session expiry, and nothing is cached")
    func productExpiry() async throws {
        let harness = try PipelineHarness()
        try harness.database.upsertRecordings([pipelineRecording(id: 1, title: "01 Lecture", day: 9)])
        harness.leccap.answer(try appFixture("okta-redirect.html"))

        await #expect(throws: LeccapDiscoveryError.sessionExpired) {
            try await harness.work.run(.resolve(recordingID: 1), publisher: nil)
        }
        #expect(try harness.database.cachedPlaybackInfo(recordingID: 1) == nil)
    }

    @Test("A Drive sign-in failure during slide sync reaches the pipeline as signInNeeded")
    func driveExpiry() async throws {
        let harness = try PipelineHarness(drive: FailingDrive(error: GoogleError.signInNeeded))
        try harness.database.setCourseSettings(CourseSettings(discussionChoice: .all, slideFolderID: "fake-folder"), courseID: 1)

        await #expect(throws: GoogleError.signInNeeded) {
            try await harness.work.run(.syncSlides(courseID: 1), publisher: nil)
        }
    }

    @Test("Publishing sends final transcripts of kept recordings, indexes, and moves a file when its topic changes")
    func publishing() async throws {
        let harness = try PipelineHarness()
        let database = harness.database
        try database.upsertRecordings([
            pipelineRecording(id: 1, title: "Lecture recorded on 9/2/2030", day: 2),
            pipelineRecording(id: 2, title: "02 Second Topic", day: 4),
            pipelineRecording(id: 3, title: "1 Other section", day: 5, fileUnder: "Discussion - 012", kind: .discussion, section: "012"),
        ])
        for id in [1, 3] {
            try database.saveTranscript([TranscriptSegment(start: 0, end: 5, text: "Final words.", source: .leccap)], state: .final, recordingID: id)
        }
        try database.saveTranscript([TranscriptSegment(start: 0, text: "Draft.", source: .parakeet)], state: .temporary, recordingID: 2)
        let publisher = FakePublisher()

        _ = try await harness.work.run(.publish, publisher: publisher)
        let first = publisher.lastEntries
        #expect(first.map(\.entry.path) == ["fall-2030/demo101/lectures/01-untitled.md"])
        #expect(first.first?.renamedFrom == nil)

        // Slides arrive and name lecture 1, so the file moves.
        let deck = SlideDeckRecord(
            driveFileID: "fake-file", fileName: "lec01-intro.pdf", modifiedTime: septemberDate(day: 1), stem: "01-intro",
            lectures: 1...1, discussion: nil, topic: "Course Introduction", pdfPath: "/nonexistent/01-intro.pdf",
            textPath: "/nonexistent/01-intro.md", nameIssue: nil
        )
        try database.setCourseSettings(CourseSettings(discussionChoice: .section("011"), slideFolderID: "fake-folder"), courseID: 1)
        try DatabaseSlideDeckStore(database: database).saveDecks([deck], inFolder: "fake-folder")

        _ = try await harness.work.run(.publish, publisher: publisher)
        let second = try #require(publisher.lastEntries.first)
        #expect(second.entry.path == "fall-2030/demo101/lectures/01-course-introduction.md")
        #expect(second.renamedFrom == "fall-2030/demo101/lectures/01-untitled.md")
        #expect(second.entry.slidesPath == "fall-2030/demo101/slides/01-intro.pdf")
    }

    @Test("topics.tsv titles recordings and holds some back, and an extra without a number is published under its title")
    func publishTopics() async throws {
        let harness = try PipelineHarness()
        let database = harness.database
        try database.upsertRecordings([
            pipelineRecording(id: 1, title: "Lecture recorded on 9/2/2030", day: 2),
            pipelineRecording(id: 2, title: "02 Second Topic", day: 4),
            pipelineRecording(id: 3, title: "Lecture recorded on 9/6/2030", day: 6),
            pipelineRecording(id: 4, title: "Midterm Review Session", day: 8),
        ])
        for id in 1...4 {
            try database.saveTranscript([TranscriptSegment(start: 0, end: 5, text: "Final words.", source: .leccap)], state: .final, recordingID: id)
        }
        let context = harness.folder.appending(path: "context/fall-2030/demo101", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: context, withIntermediateDirectories: true)
        try Data("# comment\n1\tGraph Walks\n3\t-\n".utf8).write(to: context.appending(path: "topics.tsv"))
        let publisher = FakePublisher()

        _ = try await harness.work.run(.publish, publisher: publisher)
        #expect(publisher.lastEntries.map(\.entry.path) == [
            "fall-2030/demo101/lectures/01-graph-walks.md",
            "fall-2030/demo101/lectures/02-second-topic.md",
            "fall-2030/demo101/lectures/midterm-review-session.md",
        ])
    }

    @Test("With no publisher, publishing does nothing")
    func publishingOff() async throws {
        let harness = try PipelineHarness()
        #expect(try await harness.work.run(.publish, publisher: nil).isEmpty)
        #expect(try harness.database.publishedPaths().isEmpty)
    }

    @Test("Deck topics come from the first slide's title, or else the stem")
    func deckTopics() {
        func deck(_ stem: String, _ lectures: ClosedRange<Int>?, topic: String?) -> SlideDeckRecord {
            SlideDeckRecord(
                driveFileID: stem, fileName: stem, modifiedTime: .distantPast, stem: stem, lectures: lectures,
                discussion: nil, topic: topic, pdfPath: "", textPath: "", nameIssue: nil
            )
        }
        let topics = DeckTopics.byLecture([
            deck("07-08-query-plans", 7...8, topic: nil),
            deck("06-relational-algebra", 6...6, topic: "Relational Algebra"),
            deck("08-other", 8...8, topic: "Ignored, lecture 8 is taken"),
            deck("midterm-review", nil, topic: "No lecture"),
        ])
        #expect(topics == [6: "Relational Algebra", 7: "Query Plans", 8: "Query Plans"])
        #expect(PipelineWork.vocabularyName(deck("07-08-query-plans", 7...8, topic: nil)) == "007-008-07-08-query-plans")
    }

    @Test("Job kinds and keys round-trip through the queue")
    func jobIdentity() {
        let jobs: [PipelineJob] = [
            .discover, .resolve(recordingID: 4), .fetchAudio(recordingID: 4), .transcribe(recordingID: 4),
            .finalize(recordingID: 4), .checkCaptions, .syncSlides(courseID: 9), .publish,
        ]
        for job in jobs {
            #expect(PipelineJob(kind: job.kind, key: job.key) == job)
        }
        #expect(PipelineJob(kind: "resolve", key: "all") == nil)
        #expect(PipelineJob(kind: "unknown", key: "1") == nil)
    }
}

@Suite("Pipeline scheduling")
struct PipelineSchedulingTests {
    @Test("A lecture is soon in the two hours before its usual start, on its usual weekdays")
    func lectureSoon() {
        let detroit = TimeZone(identifier: "America/Detroit")!
        let lecture = CourseSection(number: "001", kind: .lecture, usualWeekdays: [.tuesday], usualStart: ClockTime(hour: 12, minute: 0))
        // September 3, 2030 is a Tuesday.
        func at(day: Int, hour: Int) -> Bool {
            Pipeline.lectureSoon([lecture], at: septemberDate(day: day, hour: hour), timeZone: detroit)
        }
        #expect(at(day: 3, hour: 10))
        #expect(at(day: 3, hour: 12))
        #expect(!at(day: 3, hour: 9))
        #expect(!at(day: 3, hour: 13))
        #expect(!at(day: 4, hour: 11))
        let discussion = CourseSection(number: "011", usualWeekdays: [.tuesday], usualStart: ClockTime(hour: 12, minute: 0))
        #expect(!Pipeline.lectureSoon([discussion], at: septemberDate(day: 3, hour: 11), timeZone: detroit))
    }

    @Test("Waking the idle pipeline runs newly queued work at once, not after the idle wait")
    func wakeEndsTheIdleWait() async throws {
        let harness = try PipelineHarness()
        let pipeline = Pipeline(database: harness.database, work: harness.work, events: PipelineEvents(), signedIn: [.umich, .google])
        await pipeline.start()
        defer { Task { await pipeline.stop() } }
        // The launch cycle's discovery has ended, so nothing but `wake` starts another cycle within the minute.
        let discover = { try harness.database.job(kind: "discover", key: "all") }
        #expect(try await eventually { try discover().map { $0.state != .running } == true })

        try harness.database.upsertRecordings([pipelineRecording(id: 1, title: "01 Lecture", day: 9)])
        _ = try harness.database.enqueueJob(kind: "resolve", key: "1", runAt: Date.distantPast)
        await pipeline.wake()

        #expect(try await eventually { try harness.database.job(kind: "resolve", key: "1")?.state == .succeeded })
    }

    @Test("An expired UMich session is reported, and Leccap jobs then wait without using attempts")
    func expiryPausesJobs() async throws {
        let harness = try PipelineHarness()
        try harness.database.upsertRecordings([pipelineRecording(id: 1, title: "01 Lecture", day: 9)])
        harness.leccap.answer(try appFixture("okta-redirect.html"))
        let events = PipelineEvents()
        let heard = events.stream()
        let pipeline = Pipeline(
            database: harness.database, work: harness.work, events: events,
            signedIn: [.umich, .google],
            // Retries are due at once, so only the pause keeps the job from running again.
            policy: RetryPolicy(maxAttempts: 5, initialDelay: 0, maxDelay: 0)
        )
        await pipeline.start()
        defer { Task { await pipeline.stop() } }

        var iterator = heard.makeAsyncIterator()
        var expired = false
        while let event = await iterator.next() {
            if case .service(.sessionExpired(.umich)) = event {
                expired = true
                break
            }
        }
        #expect(expired)
        // The runner puts the job back just after the event.
        let resolve = { try harness.database.job(kind: "resolve", key: "1") }
        #expect(try await eventually { try resolve()?.state == .queued })
        // Discovery ran at launch too, so it may have made its own request before the pause.
        let requests = harness.leccap.requests
        await pipeline.cycle()
        await pipeline.cycle()
        try await Task.sleep(for: .milliseconds(500))
        #expect(try resolve()?.attempts == 0)
        #expect(try resolve()?.state == .queued)
        #expect(harness.leccap.requests == requests)
    }

    @Test("A job that failed for good runs again when queued an hour after its last run, but not sooner")
    func failedJobsRetryAfterCoolOff() async throws {
        let harness = try PipelineHarness()
        let database = harness.database
        try database.upsertRecordings([
            pipelineRecording(id: 1, title: "01 Failed long ago", day: 9),
            pipelineRecording(id: 2, title: "02 Failed just now", day: 10),
        ])
        for (key, lastRun) in [("1", Date().addingTimeInterval(-2 * 3_600)), ("2", Date())] {
            _ = try database.enqueueJob(kind: "resolve", key: key, runAt: lastRun)
            let claimed = try #require(try database.claimJob(kind: "resolve", now: lastRun))
            try database.failJob(id: claimed.id, message: "unexpected response", retryAt: nil)
        }
        let pipeline = Pipeline(database: database, work: harness.work, events: PipelineEvents(), signedIn: [.umich, .google])
        await pipeline.start()
        defer { Task { await pipeline.stop() } }

        #expect(try await eventually { try database.job(kind: "resolve", key: "1")?.state == .succeeded })
        #expect(try database.job(kind: "resolve", key: "2")?.state == .failed)
    }
}

/// Whether `condition` holds within five seconds, checked every 20 ms.
private func eventually(_ condition: () throws -> Bool) async throws -> Bool {
    for _ in 0..<250 {
        if try condition() { return true }
        try await Task.sleep(for: .milliseconds(20))
    }
    return try condition()
}

@Suite("Database for the pipeline")
struct PipelineDatabaseTests {
    @Test("Slide deck records round-trip through the store adapter")
    func slideDeckStore() throws {
        let harness = try PipelineHarness()
        let store = DatabaseSlideDeckStore(database: harness.database)
        #expect(try store.decks(inFolder: "fake-folder").isEmpty)
        let deck = SlideDeckRecord(
            driveFileID: "fake-file", fileName: "lec02-joins.pdf", modifiedTime: septemberDate(day: 1), stem: "02-joins",
            lectures: 2...2, discussion: nil, topic: "Joins", pdfPath: "/fake.pdf", textPath: "/fake.md", nameIssue: nil
        )
        try store.saveDecks([deck], inFolder: "fake-folder")
        #expect(try store.decks(inFolder: "fake-folder") == [deck])
    }

    @Test("The discovery adapter reads the saved course and keeps the owner's fields")
    func discoveryStore() throws {
        let harness = try PipelineHarness()
        let store = DatabaseDiscoveryStore(database: harness.database)
        #expect(try store.course(id: 1)?.discussionChoice == .section("011"))
        #expect(try store.course(id: 99) == nil)
    }
}

@Suite("Banner text for errors")
struct UserMessageTests {
    @Test("Errors with fixed text keep it, and anything else is replaced")
    func fixedText() {
        #expect(UserMessage.text(for: LeakyPublishError()) == UserMessage.generic)
        #expect(UserMessage.text(for: CocoaError(.fileNoSuchFile)) == UserMessage.generic)
        #expect(UserMessage.text(for: ServiceError.signedOut("Google Drive")) == "Sign in to Google Drive first.")
        #expect(UserMessage.text(for: LeccapDiscoveryError.sessionExpired).contains("UMich"))
        #expect(!UserMessage.text(for: MigrationError.missingSource("/Users/someone/secret")).contains("/Users"))
    }
}
