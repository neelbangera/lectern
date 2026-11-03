import Foundation
import Security

/// Keychain service for the saved cookies.
private let vaultService = "com.neelbangera.lectern.umich-session"
/// Keychain account for the saved cookies.
private let vaultAccount = "session-cookies"

/// Keeps the session-only cookies in the Keychain. Canvas and Okta hold the login in cookies with no expiry date, and WebKit drops those when the app quits, so a persistent data store alone loses the session.
struct SessionCookieVault {
    /// The saved cookies, or none when nothing is saved or it can't be read.
    func load() -> [HTTPCookie] {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else {
            return []
        }
        return decodeCookies(data)
    }

    /// Replaces the saved cookies. A failed save is dropped, and the next sign-in starts from the window.
    func save(_ cookies: [HTTPCookie]) {
        guard let data = encodeCookies(cookies) else { return }
        let update = [kSecValueData as String: data] as CFDictionary
        if SecItemUpdate(baseQuery as CFDictionary, update) == errSecItemNotFound {
            var item = baseQuery
            item[kSecValueData as String] = data
            SecItemAdd(item as CFDictionary, nil)
        }
    }

    /// Deletes the saved cookies.
    func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    /// The query that finds the Keychain item.
    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: vaultService,
            kSecAttrAccount as String: vaultAccount,
        ]
    }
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
