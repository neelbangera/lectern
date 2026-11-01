import Foundation

/// The bytes of a file in `Tests/Fixtures/`, found from this file's location.
func fixtureData(_ name: String) throws -> Data {
    try Data(contentsOf: fixtureURL(name))
}

/// The text of a file in `Tests/Fixtures/`.
func fixtureText(_ name: String) throws -> String {
    try String(contentsOf: fixtureURL(name), encoding: .utf8)
}

/// The URL of a fixture: this folder, then `Tests`, then `Fixtures`.
private func fixtureURL(_ name: String) -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "Fixtures")
        .appending(path: name)
}
