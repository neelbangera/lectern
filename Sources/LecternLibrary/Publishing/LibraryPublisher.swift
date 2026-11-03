import Foundation
import LecternCore

/// Writes library changes into the `lectern-library` checkout, commits each batch, and pushes, retrying while the remote is unreachable.
public actor LibraryPublisher {
    /// Extensions of audio and video, which never go into the repository.
    private static let mediaExtensions: Set<String> = ["m4a", "mp3", "aac", "wav", "mp4", "m4v", "mov", "webm", "mkv"]

    /// Checkout of `lectern-library`, where files are written.
    private let checkout: URL
    /// Remote to push to.
    private let remote: String
    /// Seconds without a new change before the batch is committed and pushed.
    private let debounce: TimeInterval
    /// Seconds to wait before each push retry. After the last retry, the commit stays local until the next submit.
    private let retryDelays: [TimeInterval]
    private let clock: @Sendable () -> Date
    private let sleep: @Sendable (TimeInterval) async throws -> Void
    /// Hears how each batch ended: nil after it went through, or the error that stopped it.
    private let report: @Sendable ((any Error)?) -> Void

    private var pending: [LibraryChange] = []
    private var lastSubmitted: Date?
    private var worker: Task<Void, Never>?
    /// Set once a commit exists that the remote hasn't received.
    private var hasUnpushedCommits = false
    /// Why the last batch failed, or nil after a batch went through.
    private(set) var lastError: LibraryPublishError?

    /// Creates a publisher for the checkout at `checkout`. `clock` and `sleep` default to the real ones.
    public init(
        checkout: URL,
        remote: String = "origin",
        debounce: TimeInterval = 60,
        retryDelays: [TimeInterval] = [30, 120, 600, 1800],
        clock: @escaping @Sendable () -> Date = { Date() },
        sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) },
        report: @escaping @Sendable ((any Error)?) -> Void = { _ in }
    ) {
        self.report = report
        self.checkout = checkout
        self.remote = remote
        self.debounce = debounce
        self.retryDelays = retryDelays
        self.clock = clock
        self.sleep = sleep
    }

    /// Queues changes for one commit, written once no change has arrived for the debounce period. Pass no changes to push commits that an earlier push couldn't send. The returned task finishes after the batch is pushed or has failed.
    @discardableResult
    public func submit(_ changes: [LibraryChange] = []) -> Task<Void, Never> {
        pending += changes
        lastSubmitted = clock()
        if let worker {
            return worker
        }
        let task = Task { await self.run() }
        worker = task
        return task
    }

    /// Waits out the debounce period, then writes and pushes. Loops while more changes arrive.
    private func run() async {
        repeat {
            while let last = lastSubmitted, clock().timeIntervalSince(last) < debounce {
                try? await sleep(debounce - clock().timeIntervalSince(last))
            }
            lastSubmitted = nil
            await flushBatch()
        } while lastSubmitted != nil
        worker = nil
    }

    /// Commits the pending batch, then pushes if anything is unpushed. A failure is kept in `lastError`.
    private func flushBatch() async {
        let batch = pending
        pending = []
        guard !batch.isEmpty || hasUnpushedCommits else { return }
        do {
            try await commit(batch)
            if hasUnpushedCommits {
                try await pushWithRetries()
            }
            lastError = nil
            report(nil)
        } catch {
            lastError = error
            report(error)
        }
    }

    /// Writes a batch into the checkout and commits the files that differ from the last commit.
    private func commit(_ batch: [LibraryChange]) async throws(LibraryPublishError) {
        var moves: [(from: String, to: String)] = []
        var writes: [(path: String, contents: Data)] = []
        var written: [String] = []
        for change in batch {
            switch change {
            case .entry(let entry, let renamedFrom):
                guard isPublishable(entry), isWritable(entry.path) else { continue }
                if let renamedFrom, renamedFrom != entry.path, isWritable(renamedFrom) {
                    moves.append((from: renamedFrom, to: entry.path))
                }
                writes.append((path: entry.path, contents: Data(entry.markdown.utf8)))
            case .file(let path, let contents):
                guard isWritable(path), !isTranscriptPath(path) else { continue }
                writes.append((path: path, contents: contents))
            case .indexes(let courses, let entries):
                let published = entries.filter { isPublishable($0) }
                for course in courses {
                    let folder = LibraryPath.courseFolder(course)
                    let mine = published.filter { LibraryPath.courseFolder($0.course) == folder }
                    writes.append((path: LibraryPath.courseIndex(course), contents: Data(LibraryIndex.course(course, entries: mine).utf8)))
                }
                writes.append((path: LibraryPath.rootIndex, contents: Data(LibraryIndex.root(courses: courses).utf8)))
            case .written(let path):
                guard isWritable(path), fileExists(path) else { continue }
                written.append(path)
            }
        }

        // Renames come first, so the new file is written where git moved it.
        var touched: [String] = []
        for move in moves where fileExists(move.from) {
            try ensureFolder(for: move.to)
            try await git(["mv", "--", move.from, move.to])
            touched += [move.from, move.to]
        }
        for file in writes {
            try store(file.contents, at: file.path)
            touched.append(file.path)
        }
        touched += written
        guard !touched.isEmpty else { return }

        try await git(["add", "--"] + writes.map { $0.path } + written)
        // Commit only these paths, so changes the owner staged by hand stay out of it.
        let staged = try await git(["diff", "--cached", "--no-color", "--name-status", "-M", "--"] + touched)
        let lines = staged.split(separator: "\n").map(String.init)
        guard !lines.isEmpty else { return }

        let messages = lines.map(Self.describe)
        let allAdded = lines.allSatisfy { $0.hasPrefix("A") }
        let subject = messages.count == 1 ? messages[0] : "\(allAdded ? "Add" : "Update") \(messages.count) library files"
        var arguments = ["commit", "-m", subject]
        if messages.count > 1 {
            arguments += ["-m", messages.joined(separator: "\n")]
        }
        try await git(arguments + ["--"] + touched)
        hasUnpushedCommits = true
    }

    /// Pushes, waiting between attempts. After the last retry it gives up and keeps the commit in the checkout.
    private func pushWithRetries() async throws(LibraryPublishError) {
        var attempt = 0
        while true {
            do {
                try await git(["push", "--quiet", remote, "HEAD"])
                hasUnpushedCommits = false
                return
            } catch {
                guard attempt < retryDelays.count else { throw error }
                try? await sleep(retryDelays[attempt])
                attempt += 1
            }
        }
    }

    /// Whether an entry goes in the repository: its transcript is final (Leccap only, no temporary Parakeet text), and a discussion is in the chosen section. Same rule as `SectionRules.visibleRecordings`.
    private func isPublishable(_ entry: LibraryEntry) -> Bool {
        guard !entry.transcript.isEmpty, entry.transcript.allSatisfy({ $0.source == .leccap }) else { return false }
        guard entry.kind == .discussion else { return true }
        switch entry.course.discussionChoice {
        case .all: return true
        case .none: return false
        case .section(let number): return entry.section == number
        }
    }

    /// Whether `path` is a plain relative path inside the library: no empty, hidden, or parent parts, and no audio or video.
    private func isWritable(_ path: String) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !path.hasPrefix("/"), parts.allSatisfy({ !$0.isEmpty && !$0.hasPrefix(".") }) else { return false }
        return !Self.mediaExtensions.contains(URL(fileURLWithPath: path).pathExtension.lowercased())
    }

    /// Whether `path` is in a lecture or discussion folder, which only `.entry` changes may write.
    private func isTranscriptPath(_ path: String) -> Bool {
        path.split(separator: "/").contains { $0 == "lectures" || $0 == "discussions" }
    }

    /// One commit-message line for a `git diff --name-status` line, such as `Add fall-2030/demo101/README.md`.
    private static func describe(_ line: String) -> String {
        let fields = line.split(separator: "\t").map(String.init)
        guard fields.count >= 2 else { return line }
        switch fields[0].prefix(1) {
        case "A": return "Add \(fields[1])"
        case "R" where fields.count == 3: return "Rename \(fields[1]) to \(fields[2])"
        case "D": return "Remove \(fields[1])"
        default: return "Update \(fields[1])"
        }
    }

    /// Whether `path` exists in the checkout.
    private func fileExists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: checkout.appending(path: path).path)
    }

    /// Creates the folders that will hold `path`.
    private func ensureFolder(for path: String) throws(LibraryPublishError) {
        do {
            try FileManager.default.createDirectory(
                at: checkout.appending(path: path).deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
        } catch {
            throw .file(path: path)
        }
    }

    /// Writes `contents` at `path` in the checkout, creating folders as needed.
    private func store(_ contents: Data, at path: String) throws(LibraryPublishError) {
        try ensureFolder(for: path)
        do {
            try contents.write(to: checkout.appending(path: path), options: .atomic)
        } catch {
            throw .file(path: path)
        }
    }

    /// Runs git in the checkout and returns its standard output. A non-zero exit throws with git's error text.
    @discardableResult
    private func git(_ arguments: [String]) async throws(LibraryPublishError) -> String {
        let command = arguments.first ?? ""
        let result: GitProcess.Output
        do {
            result = try await GitProcess.run(arguments, in: checkout)
        } catch {
            throw .git(command: command, status: -1, message: String(describing: error))
        }
        guard result.status == 0 else {
            throw .git(command: command, status: result.status, message: result.error)
        }
        return result.output
    }
}

/// Why a publish step failed. A commit that didn't push stays in the checkout for the next submit.
public enum LibraryPublishError: Error {
    /// git exited with `status`, and `message` is its error output.
    case git(command: String, status: Int32, message: String)
    /// A file or folder in the checkout could not be written.
    case file(path: String)
}
