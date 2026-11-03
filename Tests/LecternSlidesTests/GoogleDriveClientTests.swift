import Foundation
import Testing
@testable import LecternSlides

@Suite("Google Drive client")
struct GoogleDriveClientTests {
    private func client(store: FakeTokenStore? = nil, transport: FakeGoogleTransport) -> GoogleDriveClient {
        let authorizer = GoogleAuthorizer(
            client: testClient(),
            store: store ?? FakeTokenStore(sampleTokens(now: fixedDate())),
            transport: transport,
            web: FakeWebSignIn(),
            now: { fixedDate() }
        )
        return GoogleDriveClient(authorizer: authorizer, transport: transport)
    }

    private func query(_ request: URLRequest) -> [String: String] {
        let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    private func page(_ files: String, next: String? = nil) -> Data {
        let token = next.map { #""nextPageToken":"\#($0)","# } ?? ""
        return Data(#"{\#(token)"files":[\#(files)]}"#.utf8)
    }

    private let oneFile = #"{"id":"f1","name":"lec06-RA.pdf","mimeType":"application/pdf","modifiedTime":"2026-10-01T12:34:56.789Z"}"#

    @Test func listsAFolderWithItsParentQuery() async throws {
        let transport = FakeGoogleTransport { [oneFile] _ in (page(oneFile), 200) }

        let files = try await client(transport: transport).listFiles(inFolder: "folder-1")

        #expect(files.map(\.name) == ["lec06-RA.pdf"])
        #expect(files[0].modifiedTime == ISO8601DateFormatter.fractional.date(from: "2026-10-01T12:34:56.789Z"))
        let request = try #require(transport.requests.first)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer old-access")
        #expect(query(request)["q"] == "'folder-1' in parents and trashed=false")
        #expect(query(request)["includeItemsFromAllDrives"] == "true")
    }

    @Test func aQuoteInAnIDStaysInsideTheQuery() async throws {
        let transport = FakeGoogleTransport { _ in (Data(#"{"files":[]}"#.utf8), 200) }
        _ = try await client(transport: transport).listFiles(inFolder: "a'b")
        #expect(query(try #require(transport.requests.first))["q"] == #"'a\'b' in parents and trashed=false"#)
    }

    @Test func readsEveryPage() async throws {
        let transport = FakeGoogleTransport { [oneFile] request in
            let token = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "pageToken" }?.value
            return token == nil ? (page(oneFile, next: "page-2"), 200) : (page(oneFile), 200)
        }

        let files = try await client(transport: transport).listFiles(inFolder: "folder-1")

        #expect(files.count == 2)
        #expect(query(transport.requests[1])["pageToken"] == "page-2")
    }

    @Test func foldersAsksOnlyForFolders() async throws {
        let transport = FakeGoogleTransport { _ in (Data(#"{"files":[]}"#.utf8), 200) }
        _ = try await client(transport: transport).folders()
        #expect(query(try #require(transport.requests.first))["q"] == "mimeType='application/vnd.google-apps.folder' and trashed=false")
    }

    @Test func metadataReadsOneFile() async throws {
        let transport = FakeGoogleTransport { [oneFile] _ in (Data(oneFile.utf8), 200) }
        let file = try await client(transport: transport).metadata(fileID: "f1")
        #expect(file.id == "f1")
        #expect(transport.requests[0].url?.path == "/drive/v3/files/f1")
    }

    @Test func downloadFetchesAPDFAsMedia() async throws {
        let folder = try temporaryFolder()
        let transport = FakeGoogleTransport { _ in (Data("pdf".utf8), 200) }
        let file = DriveFile(id: "f1", name: "a.pdf", mimeType: "application/pdf", modifiedTime: fixedDate())
        let destination = folder.appending(path: "a.pdf")
        try Data("older".utf8).write(to: destination)

        try await client(transport: transport).download(file, to: destination)

        #expect(try Data(contentsOf: destination) == Data("pdf".utf8))
        #expect(transport.requests[0].url?.path == "/drive/v3/files/f1")
        #expect(query(transport.requests[0])["alt"] == "media")
    }

    @Test func downloadExportsNativeSlidesAsPDF() async throws {
        let folder = try temporaryFolder()
        let transport = FakeGoogleTransport { _ in (Data("pdf".utf8), 200) }
        let file = DriveFile(id: "f2", name: "Deck", mimeType: "application/vnd.google-apps.presentation", modifiedTime: fixedDate())

        try await client(transport: transport).download(file, to: folder.appending(path: "deck.pdf"))

        #expect(transport.requests[0].url?.path == "/drive/v3/files/f2/export")
        #expect(query(transport.requests[0])["mimeType"] == "application/pdf")
    }

    @Test func aFailedDownloadWritesNothing() async throws {
        let destination = try temporaryFolder().appending(path: "a.pdf")
        let transport = FakeGoogleTransport { _ in (Data("forbidden".utf8), 403) }
        let file = DriveFile(id: "f1", name: "a.pdf", mimeType: "application/pdf", modifiedTime: fixedDate())

        await #expect(throws: GoogleError.http(403)) {
            try await client(transport: transport).download(file, to: destination)
        }
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }

    @Test func a401GetsANewTokenAndOneMoreTry() async throws {
        let transport = FakeGoogleTransport { request in
            if request.url?.host == "oauth2.googleapis.com" { return (tokenBody(), 200) }
            let accepted = request.value(forHTTPHeaderField: "Authorization") == "Bearer new-access"
            return accepted ? (Data(#"{"files":[]}"#.utf8), 200) : (Data(), 401)
        }

        _ = try await client(transport: transport).listFiles(inFolder: "folder-1")

        #expect(transport.requests.count == 3)
    }

    @Test func a401AfterTheNewTokenStops() async {
        let transport = FakeGoogleTransport { request in
            request.url?.host == "oauth2.googleapis.com" ? (tokenBody(), 200) : (Data(), 401)
        }
        await #expect(throws: GoogleError.http(401)) {
            _ = try await client(transport: transport).listFiles(inFolder: "folder-1")
        }
        #expect(transport.requests.count == 3)
    }

    @Test func errorsNameNoTokenOrURL() {
        let cases: [GoogleError] = [.http(403), .network, .signInNeeded, .signInFailed("invalid_client"), .unreadableResponse]
        for error in cases {
            let text = error.errorDescription ?? ""
            #expect(!text.contains("http"))
            #expect(!text.contains("access"))
        }
    }

    private func temporaryFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "lectern-drive-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}

private extension ISO8601DateFormatter {
    static var fractional: ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }
}
