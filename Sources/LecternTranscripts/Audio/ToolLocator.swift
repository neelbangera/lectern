import Foundation

/// Finds the command-line tools the audio steps run. Apps started from Finder don't inherit the shell's PATH, so Homebrew and `~/.local/bin` are searched too.
public struct ToolLocator: Sendable {
    /// Folders searched in order.
    public var directories: [String]

    /// Creates a locator that searches `directories` in order.
    public init(directories: [String]) {
        self.directories = directories
    }

    /// The process PATH, then Homebrew, `/usr/local/bin`, and `~/.local/bin`.
    public static var standard: ToolLocator {
        let path = ProcessInfo.processInfo.environment["PATH"]?.split(separator: ":").map(String.init) ?? []
        let extra = ["/opt/homebrew/bin", "/usr/local/bin", NSHomeDirectory() + "/.local/bin"]
        return ToolLocator(directories: path + extra)
    }

    /// The first executable named `name` in `directories`, or nil when none is installed.
    public func locate(_ name: String) -> URL? {
        directories
            .map { URL(fileURLWithPath: $0).appending(path: name) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}
