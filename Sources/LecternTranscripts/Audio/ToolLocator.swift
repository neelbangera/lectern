import Foundation

/// Finds command-line tools used by transcription steps. Apps started from Finder don't inherit the shell's PATH, so Homebrew, `~/.local/bin`, and Lectern's managed `bin` folder are searched too.
public struct ToolLocator: Sendable {
    /// Folders searched in order.
    public var directories: [String]

    /// Creates a locator that searches `directories` in order.
    public init(directories: [String]) {
        self.directories = directories
    }

    /// Lectern's own managed bin directory (`~/Library/Application Support/Lectern/bin`), where auto-installed tools such as `uv` live.
    public static var managedBinDirectory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appending(path: "Library/Application Support", directoryHint: .isDirectory)
        return support.appending(path: "Lectern/bin", directoryHint: .isDirectory)
    }

    /// The process PATH, then Lectern's managed bin directory, Homebrew, `/usr/local/bin`, and `~/.local/bin`.
    public static var standard: ToolLocator {
        let path = ProcessInfo.processInfo.environment["PATH"]?.split(separator: ":").map(String.init) ?? []
        let extra = [
            managedBinDirectory.path,
            "/opt/homebrew/bin",
            "/usr/local/bin",
            NSHomeDirectory() + "/.local/bin",
        ]
        return ToolLocator(directories: path + extra)
    }

    /// The first executable named `name` in `directories`, or nil when none is installed.
    public func locate(_ name: String) -> URL? {
        directories
            .map { URL(fileURLWithPath: $0).appending(path: name) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}
