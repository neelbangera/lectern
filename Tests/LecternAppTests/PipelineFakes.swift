import Foundation
import LecternCore
import LecternLeccap
import LecternLibrary
import LecternSlides
import Synchronization
@testable import LecternApp

// Fakes for the pipeline tests. Every course, recording, and response is made up; nothing touches the network or the Mac's tools.

/// The bytes of a file in `Tests/Fixtures/`.
func appFixture(_ name: String) throws -> Data {
    try Data(contentsOf: URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Fixtures/\(name)"))
}

/// A Leccap fetcher that answers every product request with the current scripted body, and counts requests.
final class FakeLeccap: LeccapSessionFetcher {
    private let state: Mutex<(body: Data, finalURL: URL?, requests: Int)>

    init(body: Data, finalURL: URL? = nil) {
        state = Mutex((body, finalURL, 0))
    }

    /// Answers with a fixture from now on.
    func answer(_ body: Data, finalURL: URL? = nil) {
        state.withLock { $0.body = body; $0.finalURL = finalURL }
    }

    var requests: Int { state.withLock { $0.requests } }

    func fetch(_ url: URL) async throws -> FetchedResponse {
        state.withLock { current in
            current.requests += 1
            return FetchedResponse(body: current.body, finalURL: current.finalURL)
        }
    }
}

/// Audio that is a small file of made-up bytes.
struct FakeAudio: SpeechAudioMaking {
    func fetchSpeechAudio(from source: URL, into directory: URL) async throws -> URL {
        let file = directory.appending(path: "speech.m4a")
        try Data("fake audio".utf8).write(to: file)
        return file
    }
}

/// A transcriber that returns two made-up Parakeet segments.
struct FakeTranscriber: SpeechTranscribing {
    func transcribe(_ audio: URL, into directory: URL) async throws -> [TranscriptSegment] {
        guard FileManager.default.fileExists(atPath: audio.path) else { throw CocoaError(.fileNoSuchFile) }
        return [
            TranscriptSegment(start: 0, end: 4, text: "Temporary words one.", source: .parakeet),
            TranscriptSegment(start: 4, end: 9, text: "Temporary words two.", source: .parakeet),
        ]
    }
}

/// A Drive client that fails every call with `error`.
struct FailingDrive: DriveClient {
    let error: any Error

    func listFiles(inFolder folderID: String) async throws -> [DriveFile] { throw error }
    func download(_ file: DriveFile, to destination: URL) async throws { throw error }
}

/// A converter that is never available.
struct NoConverter: PresentationConverter {
    var isAvailable: Bool { false }
    func convertToPDF(_ source: URL, in directory: URL) async throws -> URL { throw SlideSyncError.converterMissing }
}

/// A publisher that keeps every batch it is given.
final class FakePublisher: LibraryPublishing {
    private let batches = Mutex<[[LibraryChange]]>([])

    func publish(_ changes: [LibraryChange]) async {
        batches.withLock { $0.append(changes) }
    }

    /// The entries of the last batch.
    var lastEntries: [(entry: LibraryEntry, renamedFrom: String?)] {
        batches.withLock { $0.last ?? [] }.compactMap {
            if case .entry(let entry, let renamedFrom) = $0 { (entry, renamedFrom) } else { nil }
        }
    }

    var batchCount: Int { batches.withLock { $0.count } }

    /// The paths of every `.written` change, across all batches.
    var writtenPaths: [String] {
        batches.withLock { $0.flatMap { $0 } }.compactMap {
            if case .written(let path) = $0 { path } else { nil }
        }
    }
}

/// A Detroit date in September 2030.
func septemberDate(day: Int, hour: Int = 10) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Detroit")!
    return calendar.date(from: DateComponents(year: 2030, month: 9, day: day, hour: hour))!
}

/// A made-up recording in course 1.
func pipelineRecording(
    id: Int,
    title: String,
    day: Int,
    fileUnder: String = "Lecture - 001",
    kind: RecordingKind = .lecture,
    section: String? = nil,
    isJunk: Bool = false,
    isHidden: Bool = false
) -> Recording {
    Recording(
        id: id, playerKey: "fake-key-\(id)", courseID: 1, rawTitle: title, fileUnder: fileUnder,
        start: septemberDate(day: day), duration: 0, kind: kind, section: section, isJunk: isJunk, isHidden: isHidden
    )
}

/// A pipeline's work on an in-memory database with DEMO 101 followed, choosing discussion section 011.
struct PipelineHarness {
    let database: LocalDatabase
    let leccap: FakeLeccap
    let work: PipelineWork
    let folder: URL

    init(drive: (any DriveClient)? = nil, now: Date = septemberDate(day: 10)) throws {
        database = try LocalDatabase.inMemory()
        try database.upsertCourse(Course(
            id: 1, code: "DEMO 101", slug: "demo101", term: "Fall 2030", termSlug: "fall-2030",
            sitekey: "fakesite", isFollowed: true
        ))
        try database.setCourseSettings(CourseSettings(discussionChoice: .section("011")), courseID: 1)
        leccap = FakeLeccap(body: try appFixture("product-captions-pending.json"))
        folder = try makeTemporaryFolder()
        var work = PipelineWork(
            database: database,
            fetcher: leccap,
            drive: drive,
            converter: NoConverter(),
            audio: FakeAudio(),
            transcriber: FakeTranscriber(),
            words: WordFrequencies { { _ in 0 } },
            folders: PipelineFolders(root: folder)
        )
        work.pause = { _ in }
        work.now = { now }
        self.work = work
    }

    /// Runs a job and its follow-ups until none are left, and returns every job run, in order.
    @discardableResult
    func runAll(_ first: PipelineJob, publisher: (any LibraryPublishing)? = nil) async throws -> [PipelineJob] {
        var queue = [first]
        var ran: [PipelineJob] = []
        while !queue.isEmpty {
            let job = queue.removeFirst()
            ran.append(job)
            queue += try await work.run(job, publisher: publisher)
        }
        return ran
    }
}
