import Foundation

/// The Drive API calls Lectern makes, all of them read-only.
public struct GoogleDriveClient: DriveClient {
    private static let folderType = "application/vnd.google-apps.folder"
    private static let slidesType = "application/vnd.google-apps.presentation"
    private static let fileFields = "id,name,mimeType,modifiedTime"
    private static let filesEndpoint = URL(string: "https://www.googleapis.com/drive/v3/files")!

    private let authorizer: GoogleAuthorizer
    private let transport: any GoogleTransport

    /// Creates a client that signs its requests with `authorizer`.
    public init(authorizer: GoogleAuthorizer, transport: any GoogleTransport) {
        self.authorizer = authorizer
        self.transport = transport
    }

    public func listFiles(inFolder folderID: String) async throws -> [DriveFile] {
        try await list(query: "'\(queryEscaped(folderID))' in parents and trashed=false")
    }

    /// Every folder the account can see, its own and shared with it, by name.
    public func folders() async throws -> [DriveFile] {
        try await list(query: "mimeType='\(Self.folderType)' and trashed=false")
    }

    /// One file or folder's details.
    public func metadata(fileID: String) async throws -> DriveFile {
        let url = fileURL(fileID, query: [
            URLQueryItem(name: "fields", value: Self.fileFields),
            URLQueryItem(name: "supportsAllDrives", value: "true"),
        ])
        let body = try await signedData(url)
        return try decode(FileRecord.self, from: body).driveFile()
    }

    /// Replaces any file already at `destination`.
    public func download(_ file: DriveFile, to destination: URL) async throws {
        let url = file.mimeType == Self.slidesType
            ? fileURL(file.id, suffix: "export", query: [URLQueryItem(name: "mimeType", value: "application/pdf")])
            : fileURL(file.id, query: [
                URLQueryItem(name: "alt", value: "media"),
                URLQueryItem(name: "supportsAllDrives", value: "true"),
            ])
        let saved = try await signedDownload(url)
        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: saved, to: destination)
        } catch {
            try? FileManager.default.removeItem(at: saved)
            throw error
        }
    }

    /// Reads every page of a `files.list` query.
    private func list(query: String) async throws -> [DriveFile] {
        var files: [DriveFile] = []
        var pageToken: String?
        repeat {
            var items = [
                URLQueryItem(name: "q", value: query),
                URLQueryItem(name: "fields", value: "nextPageToken,files(\(Self.fileFields))"),
                URLQueryItem(name: "orderBy", value: "name"),
                URLQueryItem(name: "pageSize", value: "1000"),
                URLQueryItem(name: "includeItemsFromAllDrives", value: "true"),
                URLQueryItem(name: "supportsAllDrives", value: "true"),
            ]
            if let pageToken {
                items.append(URLQueryItem(name: "pageToken", value: pageToken))
            }
            let body = try await signedData(Self.filesEndpoint.appending(queryItems: items))
            let page = try decode(FilePage.self, from: body)
            files += try page.files.map { try $0.driveFile() }
            pageToken = page.nextPageToken
        } while pageToken != nil
        return files
    }

    private func fileURL(_ id: String, suffix: String? = nil, query: [URLQueryItem]) -> URL {
        var url = Self.filesEndpoint.appending(path: id, directoryHint: .notDirectory)
        if let suffix {
            url = url.appending(path: suffix, directoryHint: .notDirectory)
        }
        return url.appending(queryItems: query)
    }

    private func signedData(_ url: URL) async throws -> Data {
        let (body, status) = try await sendSigned(url) { try await transport.data(for: $0) }
        guard (200..<300).contains(status) else { throw GoogleError.http(status) }
        return body
    }

    private func signedDownload(_ url: URL) async throws -> URL {
        let (file, status) = try await sendSigned(url) { request in
            let (file, status) = try await transport.download(for: request)
            if status == 401 {
                try? FileManager.default.removeItem(at: file)
            }
            return (file, status)
        }
        guard (200..<300).contains(status) else {
            try? FileManager.default.removeItem(at: file)
            throw GoogleError.http(status)
        }
        return file
    }

    /// Sends a signed request. On a 401 it gets a different token and sends it once more, since Google can end an access token before its expiry.
    private func sendSigned<Body>(
        _ url: URL,
        send: (URLRequest) async throws -> (Body, Int)
    ) async throws -> (Body, Int) {
        let token = try await authorizer.accessToken()
        let first = try await send(signed(url, token: token))
        guard first.1 == 401 else { return first }
        let fresh = try await authorizer.accessToken(replacing: token)
        return try await send(signed(url, token: fresh))
    }

    private func signed(_ url: URL, token: String) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    private func decode<Value: Decodable>(_ type: Value.Type, from body: Data) throws -> Value {
        do {
            return try JSONDecoder().decode(type, from: body)
        } catch {
            throw GoogleError.unreadableResponse
        }
    }

    private func queryEscaped(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")
    }
}

/// One `files.list` page.
private struct FilePage: Decodable {
    let nextPageToken: String?
    let files: [FileRecord]
}

/// A file as the Drive API writes it.
private struct FileRecord: Decodable {
    let id: String
    let name: String
    let mimeType: String
    let modifiedTime: String

    func driveFile() throws -> DriveFile {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let whole = ISO8601DateFormatter()
        guard let date = formatter.date(from: modifiedTime) ?? whole.date(from: modifiedTime) else {
            throw GoogleError.unreadableResponse
        }
        return DriveFile(id: id, name: name, mimeType: mimeType, modifiedTime: date)
    }
}
