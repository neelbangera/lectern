import Foundation
import LecternCore
import LecternLeccap
import LecternLibrary
import LecternSlides
import LecternTranscripts
import Synchronization

/// What the background jobs do. Each job returns the jobs that follow it; `Pipeline` queues them.
///
/// Errors stored with a job never carry a URL, cookie, or token: Leccap failures are `LeccapDiscoveryError`, Drive failures `SlideSyncError` or `GoogleError`, and audio failures `AudioError`.
struct PipelineWork: Sendable {
    let database: LocalDatabase
    let fetcher: any LeccapSessionFetcher
    /// The Drive client, or nil in a run with no Google sign-in.
    let drive: (any DriveClient)?
    let converter: any PresentationConverter
    let audio: any SpeechAudioMaking
    let transcriber: any SpeechTranscribing
    let words: WordFrequencies
    let folders: PipelineFolders
    /// Wait before each product API request, so Leccap sees a few requests a minute at most.
    var spacing: Duration = .seconds(2)
    var pause: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    var now: @Sendable () -> Date = { Date() }
    var timeZone = TimeZone(identifier: "America/Detroit") ?? .current
    /// A whole copy of a recording already on disk, such as the player's video cache, so its audio needs no download.
    var localVideo: @Sendable (URL) -> URL? = { _ in nil }
    /// How long after a recording starts its captions are still checked for.
    var captionWindow: TimeInterval = 21 * 86_400
    /// Recordings older than this have their captions checked only every `slowCaptionCheck`, since captions usually arrive within a day.
    var freshCaptionAge: TimeInterval = 2 * 86_400
    var slowCaptionCheck: TimeInterval = 6 * 3_600
    /// When each recording's captions were last checked in this run of the app.
    let captionChecks = CaptionCheckLog()
    /// Hears each slide sync's report for its course, so the app can show what the owner needs to check.
    var slideReport: @Sendable (Course, SlideSyncReport) -> Void = { _, _ in }

    /// Runs one job and returns the jobs that follow it. `publisher` is nil while publishing is off.
    func run(_ job: PipelineJob, publisher: (any LibraryPublishing)?) async throws -> [PipelineJob] {
        switch job {
        case .discover:
            _ = try await LeccapDiscovery(fetcher: fetcher, store: DatabaseDiscoveryStore(database: database), spacing: spacing, pause: pause).discover()
            return try pendingWork()
        case .resolve(let id):
            return try await resolve(id)
        case .fetchAudio(let id):
            return try await fetchAudio(id)
        case .transcribe(let id):
            try await transcribe(id)
            return []
        case .finalize(let id):
            return try finalize(id)
        case .checkCaptions:
            return try await checkCaptions()
        case .syncSlides(let id):
            return try await syncSlides(courseID: id)
        case .publish:
            try await publish(to: publisher)
            return []
        }
    }

    // MARK: - What to do next

    /// The next job for every recording that the library keeps and that has no final transcript: resolve it, finalize it from Leccap's captions, or make a temporary transcript.
    func pendingWork() throws -> [PipelineJob] {
        var jobs: [PipelineJob] = []
        for course in try database.courses() where course.isFollowed {
            for (recording, _) in try kept(course) where recording.transcriptState != .final {
                guard let info = try database.cachedPlaybackInfo(recordingID: recording.id) else {
                    jobs.append(.resolve(recordingID: recording.id))
                    continue
                }
                if !info.captions.isEmpty {
                    jobs.append(.finalize(recordingID: recording.id))
                } else if recording.transcriptState == .none {
                    jobs.append(.fetchAudio(recordingID: recording.id))
                }
            }
        }
        return jobs
    }

    /// A followed course's recordings that the library keeps, with their names: the chosen discussion section, no junk, nothing the owner hid.
    func kept(_ course: Course) throws -> [(Recording, NamedRecording)] {
        let recordings = try database.recordings(courseID: course.id)
        let named = try names(course, recordings: recordings)
        let visible = Set(SectionRules.visibleRecordings(named, choice: course.discussionChoice).map(\.id))
        return zip(recordings, named).filter { visible.contains($0.0.id) && !$0.0.isHidden }
    }

    /// Standard names for a course's recordings, in the same order, with topics from slides where titles have none.
    func names(_ course: Course, recordings: [Recording]) throws -> [NamedRecording] {
        RecordingNaming.name(
            courseCode: course.code,
            term: course.term,
            recordings: recordings.map { RawRecording(id: $0.id, title: $0.rawTitle, start: $0.start, fileUnder: $0.fileUnder) },
            deckTopics: try deckTopics(course),
            renames: [:],
            timeZone: timeZone
        )
    }

    /// Topics from a course's lecture decks, by lecture number.
    func deckTopics(_ course: Course) throws -> [Int: String] {
        DeckTopics.byLecture(try decks(course))
    }

    /// The saved slide decks of a course's folder, or none without a folder.
    func decks(_ course: Course) throws -> [SlideDeckRecord] {
        guard let folder = course.slideFolderID else { return [] }
        return try DatabaseSlideDeckStore(database: database).decks(inFolder: folder)
    }

    // MARK: - Recordings

    /// Reads the product API, caches the playback info, then finalizes from captions or starts a temporary transcript.
    private func resolve(_ id: Int) async throws -> [PipelineJob] {
        guard let recording = try database.recording(id: id), recording.transcriptState != .final else { return [] }
        let info = try await product(for: recording)
        try database.cachePlaybackInfo(info, recordingID: id)
        if !info.captions.isEmpty {
            return [.finalize(recordingID: id)]
        }
        return recording.transcriptState == .none ? [.fetchAudio(recordingID: id)] : []
    }

    /// Fetches and compresses the audio, unless it is already on disk, then transcribes it. A recording the player cached is read from disk instead of the network.
    private func fetchAudio(_ id: Int) async throws -> [PipelineJob] {
        guard let recording = try database.recording(id: id), recording.transcriptState == .none,
              let course = try course(id: recording.courseID) else { return [] }
        guard let info = try database.cachedPlaybackInfo(recordingID: id) else { return [.resolve(recordingID: id)] }
        let destination = folders.audio(course: course, recordingID: id)
        if !FileManager.default.fileExists(atPath: destination.path) {
            let scratch = try folders.scratch()
            defer { try? FileManager.default.removeItem(at: scratch) }
            let made = try await audio.fetchSpeechAudio(from: localVideo(info.mp4URL) ?? info.mp4URL, into: scratch)
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: made, to: destination)
        }
        return [.transcribe(recordingID: id)]
    }

    /// Transcribes the audio with Parakeet and saves it, cleaned, as the temporary transcript. Does nothing once a final transcript exists.
    private func transcribe(_ id: Int) async throws {
        guard let recording = try database.recording(id: id), recording.transcriptState != .final,
              let course = try course(id: recording.courseID) else { return }
        let audioFile = folders.audio(course: course, recordingID: id)
        let scratch = try folders.scratch()
        defer { try? FileManager.default.removeItem(at: scratch) }
        let segments = try await transcriber.transcribe(audioFile, into: scratch)
        let cleaned = try clean(segments, recording: recording, course: course)
        try database.saveTranscript(cleaned, state: .temporary, recordingID: id)
    }

    /// Cleans Leccap's captions and saves them as the final transcript, then publishes.
    private func finalize(_ id: Int) throws -> [PipelineJob] {
        guard let recording = try database.recording(id: id), let course = try course(id: recording.courseID),
              let info = try database.cachedPlaybackInfo(recordingID: id), !info.captions.isEmpty else { return [] }
        let captions = info.captions.map { TranscriptSegment(start: $0.start, end: $0.end, text: $0.text, source: .leccap) }
        let cleaned = try clean(captions, recording: recording, course: course)
        try database.saveTranscript(cleaned, state: .final, recordingID: id)
        return [.publish]
    }

    /// Reads the product API again for recent kept recordings still without captions. Those that have them now are finalized. Recordings past `freshCaptionAge` are asked about only every `slowCaptionCheck`.
    private func checkCaptions() async throws -> [PipelineJob] {
        var jobs: [PipelineJob] = []
        let current = now()
        let oldest = current.addingTimeInterval(-captionWindow)
        for course in try database.courses() where course.isFollowed {
            for (recording, _) in try kept(course) where recording.transcriptState != .final && recording.start >= oldest {
                guard let cached = try database.cachedPlaybackInfo(recordingID: recording.id), cached.captions.isEmpty else {
                    continue
                }
                let fresh = current.timeIntervalSince(recording.start) < freshCaptionAge
                guard fresh || captionChecks.isDue(recording.id, every: slowCaptionCheck, now: current) else { continue }
                captionChecks.record(recording.id, at: current)
                let info = try await product(for: recording)
                try database.cachePlaybackInfo(info, recordingID: recording.id)
                if !info.captions.isEmpty {
                    jobs.append(.finalize(recordingID: recording.id))
                }
            }
        }
        return jobs
    }

    /// Runs the cleanup with the course's vocabulary. A lecture also uses its own term list.
    private func clean(_ segments: [TranscriptSegment], recording: Recording, course: Course) throws -> [TranscriptSegment] {
        let folder = try contextFolder(course)
        let lecture = recording.kind == .lecture ? (try lectureNumber(of: recording, in: course) ?? 0) : 0
        let words = self.words
        let context = try CleanupContext(folder: folder, lecture: lecture) { words.zipf($0) }
        return TranscriptCleanup.clean(segments, context: context).segments
    }

    /// The course's context folder, with empty lists until slides fill them.
    private func contextFolder(_ course: Course) throws -> URL {
        let folder = folders.context(course: course)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["glossary.txt", "names.txt"] {
            let file = folder.appending(path: name)
            if !FileManager.default.fileExists(atPath: file.path) {
                try Data().write(to: file)
            }
        }
        return folder
    }

    /// A recording's standard number among its course's recordings.
    private func lectureNumber(of recording: Recording, in course: Course) throws -> Int? {
        let recordings = try database.recordings(courseID: course.id)
        return try names(course, recordings: recordings).first { $0.id == recording.id }?.number
    }

    /// The saved course with this id.
    private func course(id: Int) throws -> Course? {
        try database.courses().first { $0.id == id }
    }

    /// One product API call for a recording, after the usual wait. Expiry and failures become `LeccapDiscoveryError`, so no URL reaches a job's error.
    private func product(for recording: Recording) async throws -> PlaybackInfo {
        try await pause(spacing)
        var components = URLComponents(string: "https://leccap.engin.umich.edu/leccap/player/api/product/")
        components?.queryItems = [URLQueryItem(name: "rk", value: recording.playerKey)]
        guard let url = components?.url else { throw LeccapDiscoveryError.unexpectedResponse(step: "request URL") }
        let response: FetchedResponse
        do {
            response = try await fetcher.fetch(url)
        } catch let error as LeccapDiscoveryError {
            throw error
        } catch let error as CancellationError {
            throw error
        } catch {
            throw LeccapDiscoveryError.requestFailed
        }
        if isSessionExpired(responseBody: String(decoding: response.body, as: UTF8.self), finalURL: response.finalURL) {
            throw LeccapDiscoveryError.sessionExpired
        }
        guard (200..<300).contains(response.statusCode) else { throw LeccapDiscoveryError.requestFailed }
        do {
            return try parseProduct(response.body)
        } catch {
            throw LeccapDiscoveryError.unexpectedResponse(step: "product")
        }
    }

    // MARK: - Slides

    /// Syncs a course's slide folder. When decks changed, rebuilds the course vocabulary and publishes, since topics may have filled in.
    private func syncSlides(courseID: Int) async throws -> [PipelineJob] {
        guard let course = try course(id: courseID), course.isFollowed, let folderID = course.slideFolderID else { return [] }
        guard let drive else { throw GoogleError.signInNeeded }
        let watched = WatchedDrive(base: drive)
        let sync = SlideSync(
            drive: watched,
            store: DatabaseSlideDeckStore(database: database),
            converter: converter,
            directory: folders.slides(course: course)
        )
        let report: SlideSyncReport
        do {
            report = try await sync.sync(folderID: folderID)
        } catch SlideSyncError.listingFailed where watched.signInNeeded {
            throw GoogleError.signInNeeded
        }
        slideReport(course, report)
        let vocabularyMissing = !FileManager.default.fileExists(atPath: folders.context(course: course).appending(path: "lectures").path)
        guard !report.changedDecks.isEmpty || vocabularyMissing else { return [] }
        try rebuildVocabulary(course)
        return [.publish]
    }

    /// Builds the course vocabulary from every saved deck's text and writes it to the context folder. The owner's `corrections.tsv` is kept.
    private func rebuildVocabulary(_ course: Course) throws {
        let decks = try decks(course).compactMap { record -> VocabularyDeck? in
            guard let markdown = try? String(contentsOfFile: record.textPath, encoding: .utf8) else { return nil }
            return VocabularyDeck(name: Self.vocabularyName(record), markdown: markdown)
        }
        guard !decks.isEmpty else { return }
        let words = self.words
        let vocabulary = VocabularyBuilder { words.zipf($0) }.build(decks: decks, courseCode: course.code)
        try vocabulary.write(to: try contextFolder(course))
    }

    /// The name the vocabulary builder reads lecture numbers from: `006-` or `007-008-` before the stem.
    static func vocabularyName(_ deck: SlideDeckRecord) -> String {
        guard let lectures = deck.lectures else { return deck.stem }
        let first = String(format: "%03d", lectures.lowerBound)
        let prefix = lectures.count > 1 ? "\(first)-\(String(format: "%03d", lectures.upperBound))" : first
        return "\(prefix)-\(deck.stem)"
    }

    // MARK: - Publishing

    /// Sends the whole library for the followed courses to the publisher: final transcripts, slide decks and their text, and indexes. Files that didn't change make no commit. With no publisher, nothing happens.
    private func publish(to publisher: (any LibraryPublishing)?) async throws {
        guard let publisher else { return }
        let plan = try libraryChanges()
        await publisher.publish(plan.changes)
        for (id, path) in plan.paths {
            try database.setPublishedPath(path, recordingID: id)
        }
    }

    /// The vocabulary the repository keeps from a course's `context/` folder: `glossary.txt` and the owner's `corrections.tsv`. Files not on disk yet are skipped.
    private func contextChanges(_ course: Course, folder: String) -> [LibraryChange] {
        let context = folders.context(course: course)
        return ["glossary.txt", "corrections.tsv"].compactMap { name in
            FileManager.default.contents(atPath: context.appending(path: name).path).map { data in
                LibraryChange.file(path: "\(folder)/context/\(name)", contents: data)
            }
        }
    }

    /// The library changes for every followed course, and the path each published recording now has.
    func libraryChanges() throws -> (changes: [LibraryChange], paths: [Int: String]) {
        let previous = try database.publishedPaths()
        let courses = try database.courses().filter(\.isFollowed)
        var changes: [LibraryChange] = []
        var entries: [LibraryEntry] = []
        var paths: [Int: String] = [:]
        for course in courses {
            let folder = LibraryPath.courseFolder(course)
            var slidePaths: [Int: (pdf: String, text: String)] = [:]
            for deck in try decks(course) {
                let pdf = "\(folder)/slides/\(deck.stem).pdf"
                let text = "\(folder)/slides/\(deck.stem).md"
                if let data = FileManager.default.contents(atPath: deck.pdfPath) {
                    changes.append(.file(path: pdf, contents: data))
                }
                if let data = FileManager.default.contents(atPath: deck.textPath) {
                    changes.append(.file(path: text, contents: data))
                }
                for number in deck.lectures ?? 0...(-1) where slidePaths[number] == nil {
                    slidePaths[number] = (pdf, text)
                }
            }
            changes += contextChanges(course, folder: folder)
            let topics = PublishTopics(folder: folders.context(course: course))
            for (recording, name) in try kept(course) where recording.transcriptState == .final {
                guard !topics.withheld.contains(recording.id),
                      let transcript = try database.transcript(recordingID: recording.id), !transcript.isEmpty else { continue }
                let slides = recording.kind == .lecture ? name.number.flatMap { slidePaths[$0] } : nil
                let entry = LibraryEntry(
                    course: course,
                    kind: recording.kind,
                    number: name.number,
                    section: recording.section,
                    // The owner's rename is the topic, so renaming a recording moves its file. `topics.tsv` comes next, ahead of the title and slides.
                    topic: recording.renameOverride ?? topics.byRecording[recording.id] ?? name.topic,
                    date: recording.start,
                    duration: max(recording.duration, transcript.compactMap { $0.end ?? $0.start }.max() ?? 0),
                    instructor: name.instructor,
                    slidesPath: slides?.pdf,
                    slideTextPath: slides?.text,
                    transcript: transcript
                )
                changes.append(.entry(entry, renamedFrom: previous[recording.id]))
                entries.append(entry)
                paths[recording.id] = entry.path
            }
        }
        changes.append(.indexes(courses: courses, entries: entries))
        return (changes, paths)
    }
}

/// A Drive client that remembers whether Google asked for a new sign-in, because slide sync reports every listing failure the same way.
private final class WatchedDrive: DriveClient {
    private let base: any DriveClient
    private let sawSignInNeeded = Mutex(false)

    init(base: any DriveClient) {
        self.base = base
    }

    /// Whether any call failed because Google needs a new sign-in.
    var signInNeeded: Bool {
        sawSignInNeeded.withLock { $0 }
    }

    func listFiles(inFolder folderID: String) async throws -> [DriveFile] {
        try await watch { try await base.listFiles(inFolder: folderID) }
    }

    func download(_ file: DriveFile, to destination: URL) async throws {
        try await watch { try await base.download(file, to: destination) }
    }

    private func watch<Value>(_ call: () async throws -> Value) async throws -> Value {
        do {
            return try await call()
        } catch GoogleError.signInNeeded {
            sawSignInNeeded.withLock { $0 = true }
            throw GoogleError.signInNeeded
        }
    }
}

/// When each recording's captions were last checked. Kept in memory, so the first check after launch asks about every recording.
final class CaptionCheckLog: Sendable {
    private let checked = Mutex<[Int: Date]>([:])

    /// Whether `every` has passed since the last check of `recordingID`, or it was never checked.
    func isDue(_ recordingID: Int, every interval: TimeInterval, now: Date) -> Bool {
        checked.withLock { $0[recordingID].map { now.timeIntervalSince($0) >= interval } ?? true }
    }

    func record(_ recordingID: Int, at date: Date) {
        checked.withLock { $0[recordingID] = date }
    }
}
