import Foundation

/// Keeps the session-only cookies in a file only the owner can read. Canvas and Okta hold the login in cookies with no expiry date, and WebKit drops those when the app quits, so a persistent data store alone loses the session. A file, not the Keychain: the app is signed without an Apple Team ID, so the Keychain asks again after every rebuild.
struct SessionCookieVault {
    /// The file holding the cookies.
    let file: URL

    /// Uses `credentials/umich-session.plist` in Lectern's Application Support folder.
    init(file: URL = credentialsFolder().appendingPathComponent("umich-session.plist")) {
        self.file = file
    }

    /// The saved cookies, or none when nothing is saved or it can't be read.
    func load() -> [HTTPCookie] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return decodeCookies(data)
    }

    /// Replaces the saved cookies. A failed save is dropped, and the next sign-in starts from the window.
    func save(_ cookies: [HTTPCookie]) {
        guard let data = encodeCookies(cookies) else { return }
        writePrivately(data, to: file)
    }

    /// Deletes the saved cookies.
    func delete() {
        try? FileManager.default.removeItem(at: file)
    }
}

/// Lectern's folder for sign-in files, in Application Support.
func credentialsFolder() -> URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Lectern/credentials", isDirectory: true)
}

/// Writes `data` to `file`, with the folder readable only by the owner (0700) and the file too (0600). Errors are dropped.
func writePrivately(_ data: Data, to file: URL) {
    let manager = FileManager.default
    let folder = file.deletingLastPathComponent()
    try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
    try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    guard (try? data.write(to: file, options: .atomic)) != nil else { return }
    try? manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
}

/// A property list of the cookies' properties, or nil when one can't be written.
func encodeCookies(_ cookies: [HTTPCookie]) -> Data? {
    let list = cookies.compactMap { cookie in
        cookie.properties.map { properties in
            Dictionary(uniqueKeysWithValues: properties.map { ($0.key.rawValue, $0.value) })
        }
    }
    return try? PropertyListSerialization.data(fromPropertyList: list, format: .binary, options: 0)
}

/// The cookies in `encodeCookies`' property list. Entries that aren't cookies are skipped.
func decodeCookies(_ data: Data) -> [HTTPCookie] {
    let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [[String: Any]]
    return (list ?? []).compactMap { entry in
        HTTPCookie(properties: Dictionary(uniqueKeysWithValues: entry.map { (HTTPCookiePropertyKey($0.key), $0.value) }))
    }
}
