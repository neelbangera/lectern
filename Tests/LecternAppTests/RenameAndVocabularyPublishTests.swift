import Foundation
import LecternCore
import LecternLibrary
import Testing
@testable import LecternApp

@Suite("Renames and course vocabulary publishing")
struct RenameAndVocabularyPublishTests {
    @Test("An owner rename becomes the topic, so the published file moves")
    func ownerRenameMovesFile() async throws {
        let harness = try PipelineHarness()
        try harness.database.upsertRecordings([
            pipelineRecording(id: 1, title: "Lecture recorded on 9/2/2030", day: 2),
        ])
        try harness.database.saveTranscript(
            [TranscriptSegment(start: 0, end: 5, text: "Final words.", source: .leccap)], state: .final, recordingID: 1
        )
        _ = try await harness.work.run(.publish, publisher: FakePublisher())

        try harness.database.setRenameOverride("Mapping ER to Relational", recordingID: 1)
        let entries = try harness.work.libraryChanges().changes.compactMap { change -> (LibraryEntry, String?)? in
            if case .entry(let entry, let renamedFrom) = change { (entry, renamedFrom) } else { nil }
        }
        let moved = try #require(entries.first)
        #expect(moved.0.path == "fall-2030/demo101/lectures/01-mapping-er-to-relational.md")
        #expect(moved.1 == "fall-2030/demo101/lectures/01-untitled.md")
    }

    @Test("A rename queues a publish, and the first check only records the renames")
    func renameQueuesPublish() async throws {
        let harness = try PipelineHarness()
        try harness.database.upsertRecordings([
            pipelineRecording(id: 1, title: "Lecture recorded on 9/2/2030", day: 2),
        ])
        let pipeline = Pipeline(database: harness.database, work: harness.work, events: PipelineEvents(), signedIn: [])

        await pipeline.queueRenamePublish()
        #expect(try harness.database.job(kind: "publish", key: "all") == nil)

        try harness.database.setRenameOverride("Mapping ER to Relational", recordingID: 1)
        await pipeline.queueRenamePublish()
        #expect(try harness.database.job(kind: "publish", key: "all")?.state == .queued)
    }

    @Test("The course's glossary and the owner's corrections are published from its context folder")
    func contextVocabularyIsPublished() async throws {
        let harness = try PipelineHarness()
        let course = try #require(try harness.database.courses().first)
        let context = harness.work.folders.context(course: course)
        try FileManager.default.createDirectory(at: context, withIntermediateDirectories: true)
        try Data("Graph walks\n".utf8).write(to: context.appending(path: "glossary.txt"))
        try Data("# heard\tcorrect\n".utf8).write(to: context.appending(path: "corrections.tsv"))

        let paths = try harness.work.libraryChanges().changes.compactMap { change -> String? in
            if case .file(let path, _) = change, path.contains("/context/") { path } else { nil }
        }
        #expect(paths == ["fall-2030/demo101/context/glossary.txt", "fall-2030/demo101/context/corrections.tsv"])
    }
}
