import Foundation
import LecternCore
import LecternLibrary
import LecternTranscripts

/// Makes speech-quality audio from a recording. `AudioFetcher` is the real one; tests pass a fake.
protocol SpeechAudioMaking: Sendable {
    /// Writes compressed audio for `source` into `directory` and returns the file.
    func fetchSpeechAudio(from source: URL, into directory: URL) async throws -> URL
}

extension AudioFetcher: SpeechAudioMaking {}

/// Transcribes audio. `ParakeetTranscriber` is the real one; tests pass a fake.
protocol SpeechTranscribing: Sendable {
    /// Transcribes `audio`, keeping work files in `directory`.
    func transcribe(_ audio: URL, into directory: URL) async throws -> [TranscriptSegment]
}

extension ParakeetTranscriber: SpeechTranscribing {}

/// Takes library changes to commit and push. `LibraryPublisher` is the real one; tests pass a fake.
protocol LibraryPublishing: Sendable {
    /// Queues changes. They are committed and pushed later, in a batch.
    func publish(_ changes: [LibraryChange]) async
}

extension LibraryPublisher: LibraryPublishing {
    func publish(_ changes: [LibraryChange]) {
        submit(changes)
    }
}

/// English word frequencies for the vocabulary check, loaded on first use and kept. A failed load reads every word as unknown.
final class WordFrequencies: @unchecked Sendable {
    private let lock = NSLock()
    private let load: () throws -> (String) -> Double
    private var lookup: ((String) -> Double)?

    /// Frequencies from `load`, run once on first use.
    init(load: @escaping () throws -> (String) -> Double) {
        self.load = load
    }

    /// The bundled English list.
    static let english = WordFrequencies { try WordFrequency.englishZipf() }

    /// The Zipf frequency of a lowercase word, 0 when unknown.
    func zipf(_ word: String) -> Double {
        let table = lock.withLock {
            if lookup == nil {
                lookup = (try? load()) ?? { _ in 0 }
            }
            return lookup!
        }
        return table(word)
    }
}

/// Where the background work keeps its files, under Lectern's support folder. None of it is published.
struct PipelineFolders: Sendable {
    /// Lectern's support folder, or a development run's folder.
    let root: URL

    /// A recording's compressed audio, such as `audio/demo301/123.m4a`.
    func audio(course: Course, recordingID: Int) -> URL {
        root.appending(path: "audio/\(course.slug)/\(recordingID).m4a")
    }

    /// The local copies of a course's slide decks.
    func slides(course: Course) -> URL {
        root.appending(path: "slides/\(course.termSlug)/\(course.slug)", directoryHint: .isDirectory)
    }

    /// A course's vocabulary for cleanup: `glossary.txt`, `names.txt`, `lectures/`, and the owner's `corrections.tsv`.
    func context(course: Course) -> URL {
        root.appending(path: "context/\(course.termSlug)/\(course.slug)", directoryHint: .isDirectory)
    }

    /// A new empty folder for one job's work files. The caller removes it.
    func scratch() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "lectern-job-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
