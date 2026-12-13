import Foundation
import LecternLibrary
import Testing
@testable import LecternApp

@Suite("Import publishing")
@MainActor
struct ImportPublishTests {
    @Test("Files the import wrote reach the publisher that turning publishing on hands to the pipeline")
    func writtenFilesWaitForThePublisher() async throws {
        let harness = try PipelineHarness()
        let publisher = FakePublisher()
        let background = LiveBackgroundWork(fetcher: harness.leccap, drive: FailingDrive(error: CancellationError()), support: harness.folder)
        background.makePublisher = { _, _ in publisher }
        await background.start(database: harness.database, signedIn: [], library: nil)

        // What approving the import does: turn publishing on, then hand over the written files straight away.
        background.setLibrary(harness.folder.appending(path: "lectern-library"))
        await background.publishWritten(["fall-2030/demo101/readings/01-notes.pdf"])

        #expect(publisher.writtenPaths == ["fall-2030/demo101/readings/01-notes.pdf"])
    }
}
