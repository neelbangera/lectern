import Foundation
@testable import LecternLibrary

// Support for LibraryPublisherTests. Everything lives in a unique temporary folder: the bare repository stands in for GitHub, and pushes never leave it.

/// A checkout and a bare remote in a temporary folder, removed when the fixture is released.
final class PublishingFixture: @unchecked Sendable {
    /// Folder holding both repositories.
    let root: URL
    /// Bare repository that the checkout pushes to.
    let remote: URL
    /// Checkout of `lectern-library`, with `remote` as its origin.
    let checkout: URL

    /// Creates an empty bare remote and a checkout that points at it. The identity is set in this repository's config only.
    init() async throws {
        root = FileManager.default.temporaryDirectory.appending(path: "lectern-publish-\(UUID().uuidString)", directoryHint: .isDirectory)
        remote = root.appending(path: "remote.git", directoryHint: .isDirectory)
        checkout = root.appending(path: "lectern-library", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try await git(["init", "--bare", "--initial-branch=main", remote.path], in: root)
        try await git(["init", "--initial-branch=main", checkout.path], in: root)
        try await git(["remote", "add", "origin", remote.path])
        try await git(["config", "user.name", "Lectern Test"])
        try await git(["config", "user.email", "lectern-test@example.invalid"])
        try await git(["config", "commit.gpgsign", "false"])
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    /// A publisher for this checkout whose debounce and retry waits go through `time`.
    func publisher(time: FakeClock, debounce: TimeInterval = 30, retryDelays: [TimeInterval] = [60]) -> LibraryPublisher {
        LibraryPublisher(
            checkout: checkout,
            debounce: debounce,
            retryDelays: retryDelays,
            clock: time.now,
            sleep: time.sleep
        )
    }

    /// Makes the remote unreachable by moving the bare repository aside, as if the network were down.
    func takeRemoteOffline() throws {
        try FileManager.default.moveItem(at: remote, to: root.appending(path: "remote-offline.git", directoryHint: .isDirectory))
    }

    /// Puts the bare repository back where the checkout expects it.
    func bringRemoteOnline() throws {
        try FileManager.default.moveItem(at: root.appending(path: "remote-offline.git", directoryHint: .isDirectory), to: remote)
    }

    /// Files on the remote's `main` branch, sorted.
    func remoteFiles() async throws -> [String] {
        try await git(["--git-dir", remote.path, "ls-tree", "-r", "--name-only", "main"], in: root)
            .split(separator: "\n").map(String.init).sorted()
    }

    /// Text of a file on the remote's `main` branch.
    func remoteText(_ path: String) async throws -> String {
        try await git(["--git-dir", remote.path, "show", "main:\(path)"], in: root)
    }

    /// Number of commits on the remote.
    func remoteCommitCount() async throws -> Int {
        try await commitCount(["--git-dir", remote.path], in: root)
    }

    /// Subjects of the remote's commits, newest first.
    func remoteSubjects() async throws -> [String] {
        try await subjects(["--git-dir", remote.path], in: root)
    }

    /// Subjects of the checkout's commits, newest first.
    func localSubjects() async throws -> [String] {
        try await subjects([], in: checkout)
    }

    /// Commit count for the repository that `options` select.
    private func commitCount(_ options: [String], in directory: URL) async throws -> Int {
        let count = try await git(options + ["rev-list", "--all", "--count"], in: directory)
        return Int(count.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }

    /// Commit subjects for the repository that `options` select, or none when nothing is committed yet.
    private func subjects(_ options: [String], in directory: URL) async throws -> [String] {
        guard try await commitCount(options, in: directory) > 0 else { return [] }
        return try await git(options + ["log", "--all", "--format=%s"], in: directory)
            .split(separator: "\n").map(String.init)
    }

    /// Runs git in `directory` (the checkout by default) and returns its output. A non-zero exit throws.
    @discardableResult
    private func git(_ arguments: [String], in directory: URL? = nil) async throws -> String {
        let result = try await GitProcess.run(arguments, in: directory ?? checkout)
        guard result.status == 0 else {
            throw FixtureError(command: arguments.joined(separator: " "), message: result.error)
        }
        return result.output
    }
}

/// A git command in a fixture failed.
struct FixtureError: Error, CustomStringConvertible {
    let command: String
    let message: String

    var description: String {
        "git \(command) failed: \(message)"
    }
}

/// A clock for tests. A debounce or retry wait ends only when the test allows it, and then the clock moves forward by that wait.
final class FakeClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date
    private var allowed = 0
    private var requested: [TimeInterval] = []

    init(_ start: Date) {
        current = start
    }

    /// The fake time now.
    func now() -> Date {
        lock.withLock { current }
    }

    /// Every wait requested so far, in seconds.
    var sleeps: [TimeInterval] {
        lock.withLock { requested }
    }

    /// Suspends until the publisher has requested `count` waits in all.
    func waitForSleeps(_ count: Int) async {
        while sleeps.count < count {
            await Task.yield()
        }
    }

    /// Lets the next wait end.
    func allowSleep() {
        lock.withLock { allowed += 1 }
    }

    /// The publisher's wait: records the request, then blocks until the test allows it.
    func sleep(_ seconds: TimeInterval) async {
        lock.withLock { requested.append(seconds) }
        while lock.withLock({ allowed == 0 }) {
            await Task.yield()
        }
        lock.withLock {
            allowed -= 1
            current += seconds
        }
    }
}
