import Foundation

/// Launch checks for the command-line tools that background jobs call. The lookup is injected, so tests never touch the Mac's tools.
public struct ToolCheck: Sendable {
    /// A command-line tool the app looks for, by executable name.
    public struct Tool: Hashable, Sendable {
        /// Executable name, for example `ffmpeg`.
        public let name: String
        /// Whether the app cannot work without it; an optional tool only limits a feature.
        public let isRequired: Bool

        /// A tool with the given executable name and requirement.
        public init(name: String, isRequired: Bool) {
            self.name = name
            self.isRequired = isRequired
        }
    }

    /// Which checked tools were not found, in the order they were checked.
    public struct Report: Equatable, Sendable {
        /// Missing tools the app cannot work without.
        public let missingRequired: [String]
        /// Missing tools that only limit a feature, such as slide conversion.
        public let missingOptional: [String]
    }

    /// Answers whether an executable with this name is installed.
    public typealias Lookup = @Sendable (String) -> Bool

    /// The tools checked at launch. Core playback, audio extraction (AVFoundation), and local temporary transcripts (`uv`, auto-installed on first use) need no pre-installed CLI tools.
    /// `git` (optional GitHub library mirror) and `soffice` (optional `.pptx` slide conversion) are optional.
    public static let launchTools: [Tool] = [
        Tool(name: "git", isRequired: false),
        Tool(name: "soffice", isRequired: false),
    ]

    /// Homebrew and `~/.local/bin` (where uv installs itself), which GUI apps miss because they get a short PATH. Matches `ToolLocator.standard`, which the jobs use.
    private static let extraDirectories = ["/opt/homebrew/bin", "/usr/local/bin", NSHomeDirectory() + "/.local/bin"]

    private let tools: [Tool]
    private let lookup: Lookup

    /// A check of `tools` (the launch tools by default) that finds each one with `lookup`.
    public init(tools: [Tool] = ToolCheck.launchTools, lookup: @escaping Lookup) {
        self.tools = tools
        self.lookup = lookup
    }

    /// Looks up every tool and reports the required and optional ones that are missing.
    public func check() -> Report {
        let missing = tools.filter { !lookup($0.name) }
        return Report(
            missingRequired: missing.filter(\.isRequired).map(\.name),
            missingOptional: missing.filter { !$0.isRequired }.map(\.name)
        )
    }

    /// The entries of `path` in order, then the Homebrew directories and `~/.local/bin`, with repeats removed.
    public static func searchDirectories(path: String?) -> [String] {
        let fromPath = (path ?? "").split(separator: ":").map(String.init)
        var seen = Set<String>()
        return (fromPath + extraDirectories).filter { seen.insert($0).inserted }
    }

    /// A lookup that finds an executable in `searchDirectories(path:)` by checking the file system; `path` defaults to this process's PATH.
    public static func systemLookup(path: String? = ProcessInfo.processInfo.environment["PATH"]) -> Lookup {
        let directories = searchDirectories(path: path)
        return { name in
            directories.contains { directory in
                FileManager.default.isExecutableFile(atPath: (directory as NSString).appendingPathComponent(name))
            }
        }
    }
}
