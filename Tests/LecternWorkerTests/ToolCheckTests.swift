import Foundation
import Testing
@testable import LecternWorker

/// A lookup that finds only the names in `installed`.
private func lookup(_ installed: Set<String>) -> ToolCheck.Lookup {
    { installed.contains($0) }
}

@Test func allToolsPresentReportsNothingMissing() {
    let check = ToolCheck(lookup: lookup(["ffmpeg", "uv", "git", "soffice"]))
    #expect(check.check() == ToolCheck.Report(missingRequired: [], missingOptional: []))
}

@Test func oneRequiredToolMissingIsReportedAsRequired() {
    let check = ToolCheck(lookup: lookup(["uv", "git", "soffice"]))
    #expect(check.check() == ToolCheck.Report(missingRequired: ["ffmpeg"], missingOptional: []))
}

@Test func onlyOptionalToolMissingIsReportedAsOptional() {
    let check = ToolCheck(lookup: lookup(["ffmpeg", "uv", "git"]))
    #expect(check.check() == ToolCheck.Report(missingRequired: [], missingOptional: ["soffice"]))
}

@Test func severalMissingToolsKeepTheCheckOrder() {
    let check = ToolCheck(lookup: lookup(["git"]))
    #expect(check.check() == ToolCheck.Report(missingRequired: ["ffmpeg", "uv"], missingOptional: ["soffice"]))
}

@Test func launchToolsMarkOnlyLibreOfficeAsOptional() {
    let tools = ToolCheck.launchTools
    #expect(tools.map(\.name) == ["ffmpeg", "uv", "git", "soffice"])
    #expect(tools.filter { !$0.isRequired }.map(\.name) == ["soffice"])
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
