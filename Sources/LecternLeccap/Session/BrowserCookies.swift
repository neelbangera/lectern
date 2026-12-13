import AppKit
import CommonCrypto
import Compression
import Foundation
import SQLite3

/// The hosts whose cookies carry a UMich sign-in: Okta and Shibboleth (Weblogin), Canvas, and Leccap. Only these are read from a browser.
let signInHosts = ["okta.umich.edu", "shibboleth.umich.edu", "weblogin.umich.edu", canvasDomain, leccapDomain]

/// Cookies that only exist while someone is signed in: Okta's session, Shibboleth's session, and Canvas's session. A browser profile with none of these has no sign-in to borrow.
let sessionCookieNames: Set<String> = ["idx", "sid", "__Host-shib_idp_session", "shib_idp_session", "_normandy_session", "canvas_session"]

/// Whether a cookie's domain (with or without a leading dot) is one of `signInHosts`.
func isSignInHost(_ domain: String) -> Bool {
    let host = domain.hasPrefix(".") ? String(domain.dropFirst()) : domain
    return signInHosts.contains(host)
}

/// A browser on this Mac whose UMich sign-in Lectern can borrow, so the owner signs in once in their own browser, with its saved passwords, passkeys, and Touch ID.
///
/// Safari isn't one: it never writes session cookies to disk, and Okta's session is one.
struct BrowserCookieSource: Sendable {
    enum Engine: Sendable {
        /// Chromium's `Cookies` database, encrypted with a key from the login keychain.
        case chromium(keychainService: String, keychainAccount: String)
        /// Firefox's `cookies.sqlite`, plus session cookies from its session-restore file.
        case firefox
    }

    /// The browser's name, for the log.
    let name: String
    /// The browser's bundle identifier, to put the default browser first.
    let bundleID: String
    /// The folder under `~/Library/Application Support` that holds its profiles.
    let folder: String
    let engine: Engine

    /// Every supported browser, Brave first.
    static let all: [BrowserCookieSource] = [
        chromium("Brave", "com.brave.Browser", "BraveSoftware/Brave-Browser", service: "Brave Safe Storage", account: "Brave"),
        chromium("Chrome", "com.google.Chrome", "Google/Chrome", service: "Chrome Safe Storage", account: "Chrome"),
        chromium("Arc", "company.thebrowser.Browser", "Arc/User Data", service: "Arc Safe Storage", account: "Arc"),
        chromium("Edge", "com.microsoft.edgemac", "Microsoft Edge", service: "Microsoft Edge Safe Storage", account: "Microsoft Edge"),
        chromium("Vivaldi", "com.vivaldi.Vivaldi", "Vivaldi", service: "Vivaldi Safe Storage", account: "Vivaldi"),
        chromium("Opera", "com.operasoftware.Opera", "com.operasoftware.Opera", service: "Opera Safe Storage", account: "Opera"),
        chromium("Chromium", "org.chromium.Chromium", "Chromium", service: "Chromium Safe Storage", account: "Chromium"),
        BrowserCookieSource(name: "Firefox", bundleID: "org.mozilla.firefox", folder: "Firefox", engine: .firefox),
    ]

    /// Brave, fallback Chromium browser when the default browser isn't Chromium.
    static let brave = all.first { $0.bundleID == "com.brave.Browser" }!

    /// Whether this browser stores cookies in a Chromium SQLite database that Lectern can watch for a fresh sign-in.
    var isChromium: Bool {
        if case .chromium = engine { return true }
        return false
    }

    /// Picks the best installed Chromium browser to open for UMich sign-in: the user's default browser if it's a supported Chromium browser, otherwise Brave if installed. Returns nil when none applies (so Lectern uses its built-in sign-in window).
    static func preferredSignInBrowser(
        defaultBrowserID: String?,
        isInstalled: (String) -> Bool
    ) -> BrowserCookieSource? {
        if let defaultBrowserID,
           let match = all.first(where: { $0.bundleID == defaultBrowserID && $0.isChromium }),
           isInstalled(match.bundleID) {
            return match
        }
        return isInstalled(brave.bundleID) ? brave : nil
    }

    private static func chromium(_ name: String, _ bundleID: String, _ folder: String, service: String, account: String) -> Self {
        BrowserCookieSource(name: name, bundleID: bundleID, folder: folder, engine: .chromium(keychainService: service, keychainAccount: account))
    }

    /// The browsers in the order to try: Brave, then the default browser, then the rest.
    static func ordered(defaultBrowserID: String?) -> [BrowserCookieSource] {
        var sources = all
        if let index = sources.firstIndex(where: { $0.bundleID == defaultBrowserID }), index > 1 {
            sources.insert(sources.remove(at: index), at: 1)
        }
        return sources
    }
}

/// One browser profile that holds a UMich session cookie, found without reading any cookie value.
struct BrowserSignIn: Sendable {
    let source: BrowserCookieSource
    /// The profile folder.
    let profile: URL

    /// The profile's UMich cookies. A Chromium browser's key comes from the login keychain, so macOS may ask the owner to allow it.
    func cookies() throws -> [HTTPCookie] {
        switch source.engine {
        case let .chromium(service, account):
            let password = try keychainPassword(service: service, account: account)
            return try chromiumCookies(profile: profile, key: chromiumKey(password: password))
        case .firefox:
            return try firefoxCookies(profile: profile)
        }
    }
}

/// Errors from reading a browser's cookies. They never include cookie values.
enum BrowserCookieError: Error {
    case unreadable
    case keychainDenied
}

/// Finds browser profiles holding a UMich session cookie, in the order to try. Reads only cookie names and hosts, so no keychain prompt appears here.
func findBrowserSignIns(fileManager: FileManager = .default) -> [BrowserSignIn] {
    let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    let defaultID = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://umich.edu")!)
        .flatMap { Bundle(url: $0)?.bundleIdentifier }
    var found: [BrowserSignIn] = []
    for source in BrowserCookieSource.ordered(defaultBrowserID: defaultID) {
        let root = support.appendingPathComponent(source.folder)
        for profile in profiles(of: source, in: root, fileManager: fileManager) where hasSessionCookie(source: source, profile: profile) {
            found.append(BrowserSignIn(source: source, profile: profile))
        }
    }
    return found
}

/// The newest change to a UMich session cookie in any of `source`'s profiles, as a Chromium time, read from names and times only so no keychain prompt appears. Signing in there moves it forward. Chromium writes cookies to disk in batches, so a sign-in can take about half a minute to show.
func latestSessionCookieChange(in source: BrowserCookieSource, fileManager: FileManager = .default) -> Int64 {
    guard case .chromium = source.engine else { return 0 }
    let root = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(source.folder)
    var latest: Int64 = 0
    for profile in profiles(of: source, in: root, fileManager: fileManager) {
        guard let database = chromiumDatabase(in: profile) else { continue }
        // Older Chromium has no `last_update_utc`; a changed value there gets a new `creation_utc` instead.
        let rows = (try? readRows(database, "SELECT host_key, name, last_update_utc, creation_utc FROM cookies"))
            ?? (try? readRows(database, "SELECT host_key, name, creation_utc, creation_utc FROM cookies"))
            ?? []
        for row in rows where isSignInHost(row[0].text) && sessionCookieNames.contains(row[1].text) {
            latest = max(latest, row[2].integer, row[3].integer)
        }
    }
    return latest
}

/// The modification times of a browser's cookie files (database, `-wal`, and `-journal`) in every profile, read with `stat` only. When it is unchanged, so are the cookies, and `latestSessionCookieChange` needn't copy and read the database. Empty for browsers that function doesn't read.
func cookieFilesStamp(in source: BrowserCookieSource, fileManager: FileManager = .default) -> [Date] {
    guard case .chromium = source.engine else { return [] }
    let root = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(source.folder)
    return profiles(of: source, in: root, fileManager: fileManager).compactMap(chromiumDatabase).flatMap { database in
        ["", "-wal", "-journal"].map { suffix in
            (try? fileManager.attributesOfItem(atPath: database.path + suffix)[.modificationDate] as? Date) ?? .distantPast
        }
    }
}

/// A browser's profile folders. Chromium keeps `Default` and `Profile N`; Firefox keeps any folder under `Profiles` with a `cookies.sqlite`.
private func profiles(of source: BrowserCookieSource, in root: URL, fileManager: FileManager) -> [URL] {
    let base = if case .firefox = source.engine { root.appendingPathComponent("Profiles") } else { root }
    let names = (try? fileManager.contentsOfDirectory(atPath: base.path)) ?? []
    return names.sorted().map { base.appendingPathComponent($0) }.filter { folder in
        switch source.engine {
        case .chromium:
            let name = folder.lastPathComponent
            return (name == "Default" || name.hasPrefix("Profile ")) && chromiumDatabase(in: folder) != nil
        case .firefox:
            return fileManager.fileExists(atPath: folder.appendingPathComponent("cookies.sqlite").path)
        }
    }
}

/// Whether a profile has an unexpired UMich session cookie, judged by names and expiry only.
private func hasSessionCookie(source: BrowserCookieSource, profile: URL) -> Bool {
    switch source.engine {
    case .chromium:
        guard let database = chromiumDatabase(in: profile) else { return false }
        let now = chromiumTime(Date())
        let rows = (try? readRows(database, "SELECT host_key, name, is_persistent, expires_utc FROM cookies")) ?? []
        return rows.contains { row in
            isSignInHost(row[0].text) && sessionCookieNames.contains(row[1].text) && (row[2].integer == 0 || row[3].integer > now)
        }
    case .firefox:
        let rows = (try? readRows(profile.appendingPathComponent("cookies.sqlite"), "SELECT host, name, expiry FROM moz_cookies")) ?? []
        let now = Int64(Date().timeIntervalSince1970)
        if rows.contains(where: { isSignInHost($0[0].text) && sessionCookieNames.contains($0[1].text) && $0[2].integer > now }) {
            return true
        }
        return firefoxSessionCookies(profile: profile).contains { isSignInHost($0.domain) && sessionCookieNames.contains($0.name) }
    }
}

// MARK: - Chromium

/// The cookie database: `Network/Cookies` in newer Chromium, `Cookies` in older.
private func chromiumDatabase(in profile: URL) -> URL? {
    ["Network/Cookies", "Cookies"].map { profile.appendingPathComponent($0) }
        .first { FileManager.default.fileExists(atPath: $0.path) }
}

/// Chromium's time: microseconds since 1601-01-01.
func chromiumTime(_ date: Date) -> Int64 {
    Int64((date.timeIntervalSince1970 + 11_644_473_600) * 1_000_000)
}

/// The date for a Chromium time.
func chromiumDate(_ time: Int64) -> Date {
    Date(timeIntervalSince1970: Double(time) / 1_000_000 - 11_644_473_600)
}

/// The browser's "Safe Storage" password from the login keychain, read through `/usr/bin/security`. Lectern has no team ID, so a keychain item it reads directly lists each build's code hash in its partition list and macOS asks again after every rebuild. Brave's item already trusts `security`, and other browsers' items keep an "Always Allow" for it, so macOS asks at most once per browser.
private func keychainPassword(service: String, account: String) throws -> Data {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
    process.arguments = ["find-generic-password", "-s", service, "-a", account, "-w"]
    let output = Pipe()
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    do {
        try process.run()
    } catch {
        throw BrowserCookieError.keychainDenied
    }
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw BrowserCookieError.keychainDenied }
    // `-w` prints the password and a newline.
    let password = data.last == UInt8(ascii: "\n") ? data.dropLast() : data
    guard !password.isEmpty else { throw BrowserCookieError.keychainDenied }
    return Data(password)
}

/// Chromium's cookie key on macOS: PBKDF2-SHA1 of the Safe Storage password, salt "saltysalt", 1003 rounds, 16 bytes.
func chromiumKey(password: Data) throws -> Data {
    var key = Data(count: kCCKeySizeAES128)
    let salt = Data("saltysalt".utf8)
    let status = key.withUnsafeMutableBytes { keyBytes in
        password.withUnsafeBytes { passwordBytes in
            salt.withUnsafeBytes { saltBytes in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    passwordBytes.baseAddress?.assumingMemoryBound(to: CChar.self), password.count,
                    saltBytes.baseAddress?.assumingMemoryBound(to: UInt8.self), salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1), 1003,
                    keyBytes.baseAddress?.assumingMemoryBound(to: UInt8.self), kCCKeySizeAES128
                )
            }
        }
    }
    guard status == kCCSuccess else { throw BrowserCookieError.unreadable }
    return key
}

/// Runs AES-128-CBC with Chromium's IV of 16 spaces and PKCS7 padding.
func chromiumAES(_ input: Data, key: Data, encrypt: Bool) throws -> Data {
    let iv = Data(repeating: 0x20, count: kCCBlockSizeAES128)
    var output = Data(count: input.count + kCCBlockSizeAES128)
    var written = 0
    let outputCount = output.count
    let status = output.withUnsafeMutableBytes { out in
        input.withUnsafeBytes { inBytes in
            key.withUnsafeBytes { keyBytes in
                iv.withUnsafeBytes { ivBytes in
                    CCCrypt(
                        CCOperation(encrypt ? kCCEncrypt : kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                        keyBytes.baseAddress, key.count, ivBytes.baseAddress,
                        inBytes.baseAddress, input.count, out.baseAddress, outputCount, &written
                    )
                }
            }
        }
    }
    guard status == kCCSuccess else { throw BrowserCookieError.unreadable }
    return output.prefix(written)
}

/// A cookie value from Chromium's `encrypted_value`. Database version 24 and later put a 32-byte hash of the host before the value.
func decryptChromiumValue(_ encrypted: Data, key: Data, databaseVersion: Int) throws -> String {
    guard encrypted.starts(with: Data("v10".utf8)) else { throw BrowserCookieError.unreadable }
    var plain = try chromiumAES(Data(encrypted.dropFirst(3)), key: key, encrypt: false)
    if databaseVersion >= 24 {
        plain = Data(plain.dropFirst(32))
    }
    guard let value = String(data: plain, encoding: .utf8) else { throw BrowserCookieError.unreadable }
    return value
}

/// The UMich cookies in a Chromium profile.
private func chromiumCookies(profile: URL, key: Data) throws -> [HTTPCookie] {
    guard let database = chromiumDatabase(in: profile) else { throw BrowserCookieError.unreadable }
    let version = Int((try? readRows(database, "SELECT value FROM meta WHERE key = 'version'"))?.first?.first?.text ?? "") ?? 0
    let rows = try readRows(
        database,
        "SELECT host_key, name, value, encrypted_value, path, expires_utc, is_secure, is_httponly, is_persistent, samesite FROM cookies"
    )
    return rows.compactMap { row in
        guard isSignInHost(row[0].text) else { return nil }
        let value = row[3].blob.isEmpty ? row[2].text : (try? decryptChromiumValue(row[3].blob, key: key, databaseVersion: version))
        guard let value else { return nil }
        let expires = row[8].integer == 0 ? nil : chromiumDate(row[5].integer)
        return makeCookie(
            domain: row[0].text, name: row[1].text, value: value, path: row[4].text, expires: expires,
            secure: row[6].integer != 0, httpOnly: row[7].integer != 0, sameSite: row[9].integer
        )
    }
}

// MARK: - Firefox

/// A session cookie from Firefox's session-restore file.
struct FirefoxSessionCookie: Decodable {
    let host: String?
    let name: String
    let value: String?
    let path: String?
    let secure: Bool?
    let httponly: Bool?

    var domain: String { host ?? "" }
}

/// The UMich cookies in a Firefox profile: saved cookies, then session cookies, which replace saved ones of the same name.
private func firefoxCookies(profile: URL) throws -> [HTTPCookie] {
    let rows = try readRows(
        profile.appendingPathComponent("cookies.sqlite"),
        "SELECT host, name, value, path, expiry, isSecure, isHttpOnly, sameSite FROM moz_cookies"
    )
    var cookies: [String: HTTPCookie] = [:]
    for row in rows where isSignInHost(row[0].text) {
        if let cookie = makeCookie(
            domain: row[0].text, name: row[1].text, value: row[2].text, path: row[3].text,
            expires: Date(timeIntervalSince1970: Double(row[4].integer)),
            secure: row[5].integer != 0, httpOnly: row[6].integer != 0, sameSite: row[7].integer
        ) {
            cookies["\(cookie.domain)|\(cookie.path)|\(cookie.name)"] = cookie
        }
    }
    for session in firefoxSessionCookies(profile: profile) where isSignInHost(session.domain) {
        if let cookie = makeCookie(
            domain: session.domain, name: session.name, value: session.value ?? "", path: session.path ?? "/",
            expires: nil, secure: session.secure ?? false, httpOnly: session.httponly ?? false, sameSite: -1
        ) {
            cookies["\(cookie.domain)|\(cookie.path)|\(cookie.name)"] = cookie
        }
    }
    return Array(cookies.values)
}

/// Firefox's session cookies, from `sessionstore-backups/recovery.jsonlz4` while it runs or `sessionstore.jsonlz4` after it quits.
private func firefoxSessionCookies(profile: URL) -> [FirefoxSessionCookie] {
    struct Session: Decodable { let cookies: [FirefoxSessionCookie]? }
    for name in ["sessionstore-backups/recovery.jsonlz4", "sessionstore.jsonlz4"] {
        guard let data = try? Data(contentsOf: profile.appendingPathComponent(name)),
              let json = decodeMozLz4(data),
              let session = try? JSONDecoder().decode(Session.self, from: json) else { continue }
        return session.cookies ?? []
    }
    return []
}

/// Decodes Mozilla's `mozLz40` format: an 8-byte magic, the size as 4 little-endian bytes, then one LZ4 block.
func decodeMozLz4(_ data: Data) -> Data? {
    let magic = Data("mozLz40\0".utf8)
    guard data.count > 12, data.starts(with: magic) else { return nil }
    let size = data[8..<12].enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
    guard size > 0, size < 512 * 1_024 * 1_024 else { return nil }
    let block = Data(data.dropFirst(12))
    var output = Data(count: size)
    let written = output.withUnsafeMutableBytes { out in
        block.withUnsafeBytes { input in
            compression_decode_buffer(
                out.baseAddress!.assumingMemoryBound(to: UInt8.self), size,
                input.baseAddress!.assumingMemoryBound(to: UInt8.self), block.count,
                nil, COMPRESSION_LZ4_RAW
            )
        }
    }
    return written == size ? output : nil
}

// MARK: - Shared

/// An `HTTPCookie`. `expires` nil makes a session cookie. `sameSite` uses Chromium's numbers: 0 none, 1 lax, 2 strict, -1 unset.
func makeCookie(
    domain: String, name: String, value: String, path: String, expires: Date?,
    secure: Bool, httpOnly: Bool, sameSite: Int64
) -> HTTPCookie? {
    var properties: [HTTPCookiePropertyKey: Any] = [
        .domain: domain, .name: name, .value: value, .path: path.isEmpty ? "/" : path,
    ]
    if let expires { properties[.expires] = expires }
    if secure { properties[.secure] = "TRUE" }
    if httpOnly { properties[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
    switch sameSite {
    case 1: properties[.sameSitePolicy] = HTTPCookieStringPolicy.sameSiteLax.rawValue
    case 2: properties[.sameSitePolicy] = HTTPCookieStringPolicy.sameSiteStrict.rawValue
    default: break
    }
    return HTTPCookie(properties: properties)
}

/// One SQLite value.
struct SQLiteValue {
    let text: String
    let integer: Int64
    let blob: Data
}

/// Reads all rows of a query from a copy of the database, so a running browser's lock doesn't get in the way.
func readRows(_ database: URL, _ sql: String) throws -> [[SQLiteValue]] {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lectern-cookies-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: folder) }
    let copy = folder.appendingPathComponent("db.sqlite")
    try FileManager.default.copyItem(at: database, to: copy)
    for suffix in ["-wal", "-journal"] {
        let side = URL(fileURLWithPath: database.path + suffix)
        try? FileManager.default.copyItem(at: side, to: URL(fileURLWithPath: copy.path + suffix))
    }
    var handle: OpaquePointer?
    guard sqlite3_open_v2(copy.path, &handle, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
        sqlite3_close(handle)
        throw BrowserCookieError.unreadable
    }
    defer { sqlite3_close(handle) }
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw BrowserCookieError.unreadable }
    defer { sqlite3_finalize(statement) }
    var rows: [[SQLiteValue]] = []
    while sqlite3_step(statement) == SQLITE_ROW {
        rows.append((0..<sqlite3_column_count(statement)).map { column in
            let text = sqlite3_column_text(statement, column).map { String(cString: $0) } ?? ""
            let count = Int(sqlite3_column_bytes(statement, column))
            let blob = sqlite3_column_blob(statement, column).map { Data(bytes: $0, count: count) } ?? Data()
            return SQLiteValue(text: text, integer: sqlite3_column_int64(statement, column), blob: blob)
        })
    }
    return rows
}
