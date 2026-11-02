import Foundation
@testable import LecternSlides

// Fakes for the Drive client, deck store, and converter that slide sync takes by injection.
// Nothing here touches the network, Google, or LibreOffice.

/// A Drive client that serves fixed folders, copies fixture files, and can fail on request.
actor FakeDriveClient: DriveClient {
    private var folders: [String: [DriveFile]] = [:]
    private var contents: [String: URL] = [:]
    private var failingIDs: Set<String> = []
    private var listingFails = false
    /// Download calls per file id, so tests can check what was fetched.
    private(set) var downloads: [String: Int] = [:]

    /// Sets the files a folder lists.
    func setFolder(_ folderID: String, files: [DriveFile]) {
        folders[folderID] = files
    }

    /// Sets the local file that a download of this Drive file copies.
    func setContent(_ fileID: String, from url: URL) {
        contents[fileID] = url
    }

    /// Makes downloads of a file fail with an error that carries a URL and a token.
    func setDownloadFails(_ fileID: String, _ fails: Bool) {
        if fails {
            failingIDs.insert(fileID)
        } else {
            failingIDs.remove(fileID)
        }
    }

    /// Makes folder listings fail with an error that carries a URL and a token.
    func setListingFails(_ fails: Bool) {
        listingFails = fails
    }

    func listFiles(inFolder folderID: String) async throws -> [DriveFile] {
        if listingFails {
            throw Self.tokenError
        }
        return folders[folderID] ?? []
    }

    func download(_ file: DriveFile, to destination: URL) async throws {
        downloads[file.id, default: 0] += 1
        if failingIDs.contains(file.id) {
            throw Self.tokenError
        }
        guard let source = contents[file.id] else {
            throw URLError(.fileDoesNotExist)
        }
        try FileManager.default.copyItem(at: source, to: destination)
    }

    /// An error shaped like the ones Drive calls produce: its description has a URL and a token.
    private static var tokenError: URLError {
        URLError(
            .badServerResponse,
            userInfo: [NSURLErrorFailingURLStringErrorKey: "https://drive.example.test/files?access_token=fake-token"]
        )
    }
}

/// A deck store kept in memory, with one list per Drive folder.
actor FakeDeckStore: SlideDeckStore {
    private var folders: [String: [SlideDeckRecord]] = [:]
    private var saveFails = false
    /// Number of saves, so tests can check when nothing was written.
    private(set) var saveCount = 0

    func decks(inFolder folderID: String) async throws -> [SlideDeckRecord] {
        folders[folderID] ?? []
    }

    /// Makes saves fail, so tests can check that local files are kept when records can't be saved.
    func setSaveFails(_ fails: Bool) {
        saveFails = fails
    }

    func saveDecks(_ decks: [SlideDeckRecord], inFolder folderID: String) async throws {
        if saveFails {
            throw SlideSyncError.storeFailed
        }
        folders[folderID] = decks
        saveCount += 1
    }

    /// Stores records for a folder, as an earlier run would have.
    func seed(_ decks: [SlideDeckRecord], inFolder folderID: String) {
        folders[folderID] = decks
    }
}

/// A converter that is installed or missing, and either copies a PDF as its output or fails.
struct FakeConverter: PresentationConverter {
    let isAvailable: Bool
    /// The PDF copied as the conversion result, or nil to make conversion fail.
    let output: URL?

    func convertToPDF(_ source: URL, in directory: URL) async throws -> URL {
        guard let output else {
            throw SlideSyncError.conversionFailed
        }
        let destination = directory.appending(path: "converted.pdf")
        try FileManager.default.copyItem(at: output, to: destination)
        return destination
    }
}

/// A fixture in Tests/Fixtures/slides, found from this source file's location.
func slideFixture(_ name: String) -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // LecternSlidesTests
        .deletingLastPathComponent()  // Tests
        .appending(path: "Fixtures/slides/\(name)")
}

/// A new empty folder for one test's files. The test removes it.
func makeTemporaryRoot() throws -> URL {
    let root = FileManager.default.temporaryDirectory
        .appending(path: "slide-sync-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return root
}

/// Noon on the given day in America/Detroit, so Drive times read the same on every machine.
func detroitDate(_ year: Int, _ month: Int, _ day: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Detroit")!
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
}
