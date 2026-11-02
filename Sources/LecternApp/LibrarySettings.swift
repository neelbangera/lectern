import Foundation

/// The library folder and GitHub repository the owner sets in Settings. They're saved in UserDefaults, like the offered-sections record. They hold no tokens: sign-ins are separate.
struct LibrarySettings: Equatable {
    /// The UserDefaults keys the values are saved under.
    static let folderKey = "libraryFolderPath"
    static let repositoryKey = "libraryRepository"

    /// The `lectern-library` checkout's full path, or nil until the owner sets one.
    let folderPath: String?
    /// The GitHub repository as `owner/name`, or nil until the owner sets one.
    let repository: String?

    /// Reads the saved values. A missing value is nil.
    init(defaults: UserDefaults) {
        folderPath = defaults.string(forKey: Self.folderKey)
        repository = defaults.string(forKey: Self.repositoryKey)
    }

    /// Settings from values that have already been checked.
    private init(checkedFolder: String, checkedRepository: String) {
        folderPath = checkedFolder
        repository = checkedRepository
    }

    /// Checks the owner's text and returns the settings to save. Both fields are trimmed. A folder path may start with `~` and must be an existing folder. The repository must be `owner/name`, so a token (which has no slash) is refused. Errors never repeat the text.
    static func validated(folder: String, repository: String) throws -> LibrarySettings {
        let folderText = folder.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !folderText.isEmpty else { throw LibrarySettingsError.emptyFolder }
        let path = (folderText as NSString).expandingTildeInPath
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw LibrarySettingsError.notAFolder
        }

        let repositoryText = repository.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = repositoryText.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts.allSatisfy(Self.isGitHubName) else {
            throw LibrarySettingsError.invalidRepository
        }
        return LibrarySettings(checkedFolder: path, checkedRepository: repositoryText)
    }

    /// Saves both values to defaults.
    func save(to defaults: UserDefaults) {
        defaults.set(folderPath, forKey: Self.folderKey)
        defaults.set(repository, forKey: Self.repositoryKey)
    }

    /// Whether one part of a repository name is a GitHub owner or repository name: non-empty ASCII letters, digits, hyphens, underscores, or periods.
    private static func isGitHubName(_ part: Substring) -> Bool {
        !part.isEmpty && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-_.".contains($0)) }
    }
}

/// Why Settings refused a library value. Its text shows under the fields.
enum LibrarySettingsError: LocalizedError, Equatable {
    case emptyFolder
    case notAFolder
    case invalidRepository

    var errorDescription: String? {
        switch self {
        case .emptyFolder: "Enter the path to the lectern-library folder."
        case .notAFolder: "That path isn't an existing folder."
        case .invalidRepository: "Enter the GitHub repository as owner/name, such as owner/lectern-library."
        }
    }
}
