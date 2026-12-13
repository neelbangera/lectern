import Foundation
import Testing
@testable import LecternWorker

/// A lookup that finds only the names in `installed`.
private func lookup(_ installed: Set<String>) -> ToolCheck.Lookup {
    { installed.contains($0) }
}

private let sampleTools = [
    ToolCheck.Tool(name: "tool-a", isRequired: true),
    ToolCheck.Tool(name: "tool-b", isRequired: true),
    ToolCheck.Tool(name: "soffice", isRequired: false),
]

@Test func allToolsPresentReportsNothingMissing() {
    let check = ToolCheck(tools: sampleTools, lookup: lookup(["tool-a", "tool-b", "soffice"]))
    #expect(check.check() == ToolCheck.Report(missingRequired: [], missingOptional: []))
}

@Test func oneRequiredToolMissingIsReportedAsRequired() {
    let check = ToolCheck(tools: sampleTools, lookup: lookup(["tool-b", "soffice"]))
    #expect(check.check() == ToolCheck.Report(missingRequired: ["tool-a"], missingOptional: []))
}

@Test func onlyOptionalToolMissingIsReportedAsOptional() {
    let check = ToolCheck(tools: sampleTools, lookup: lookup(["tool-a", "tool-b"]))
    #expect(check.check() == ToolCheck.Report(missingRequired: [], missingOptional: ["soffice"]))
}

@Test func severalMissingToolsKeepTheCheckOrder() {
    let check = ToolCheck(tools: sampleTools, lookup: lookup([]))
    #expect(check.check() == ToolCheck.Report(missingRequired: ["tool-a", "tool-b"], missingOptional: ["soffice"]))
}

@Test func launchToolsRequireNoExternalCLITools() {
    let tools = ToolCheck.launchTools
    #expect(tools.map(\.name) == ["git", "soffice"])
    #expect(tools.filter(\.isRequired).isEmpty)
    #expect(tools.filter { !$0.isRequired }.map(\.name) == ["git", "soffice"])
}

private let localBin = NSHomeDirectory() + "/.local/bin"

@Test func searchDirectoriesKeepsPathOrderThenAddsHomebrew() {
    let directories = ToolCheck.searchDirectories(path: "/usr/bin:/bin")
    #expect(directories == ["/usr/bin", "/bin", "/opt/homebrew/bin", "/usr/local/bin", localBin])
}

@Test func searchDirectoriesRemovesRepeatsAndEmptyEntries() {
    let directories = ToolCheck.searchDirectories(path: "/usr/local/bin::/usr/bin:/usr/bin")
    #expect(directories == ["/usr/local/bin", "/usr/bin", "/opt/homebrew/bin", localBin])
}

@Test func searchDirectoriesWithoutPathStillSearchesHomebrew() {
    #expect(ToolCheck.searchDirectories(path: nil) == ["/opt/homebrew/bin", "/usr/local/bin", localBin])
}

@Test func systemLookupFindsOnlyExecutablesInTheSearchPath() throws {
    let folder = try makeTemporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let executable = folder.appendingPathComponent("lectern-fake-tool")
    let plain = folder.appendingPathComponent("lectern-plain-file")
    #expect(FileManager.default.createFile(atPath: executable.path, contents: Data(), attributes: [.posixPermissions: 0o755]))
    #expect(FileManager.default.createFile(atPath: plain.path, contents: Data(), attributes: [.posixPermissions: 0o644]))

    let find = ToolCheck.systemLookup(path: folder.path)
    #expect(find("lectern-fake-tool"))
    #expect(!find("lectern-plain-file"))
    #expect(!find("lectern-absent-\(UUID().uuidString)"))
}
