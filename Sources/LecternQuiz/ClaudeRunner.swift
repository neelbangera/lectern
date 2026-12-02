import Foundation

/// One request to Claude: the prompt, the rules, the reply's JSON schema, and the model settings.
public struct ClaudeCall: Sendable, Hashable {
    /// The user prompt, sent on stdin.
    public var prompt: String
    /// The system prompt with the rules Claude follows.
    public var systemPrompt: String
    /// The JSON schema the reply must match, as JSON text.
    public var schema: String
    /// Which model answers.
    public var model: ClaudeModel
    /// How hard the model thinks.
    public var effort: ClaudeEffort
    /// Seconds to wait before the process is stopped.
    public var timeout: TimeInterval

    /// Creates a call.
    public init(prompt: String, systemPrompt: String, schema: String, model: ClaudeModel, effort: ClaudeEffort, timeout: TimeInterval) {
        self.prompt = prompt
        self.systemPrompt = systemPrompt
        self.schema = schema
        self.model = model
        self.effort = effort
        self.timeout = timeout
    }
}

/// Sends one call to Claude and returns the reply's JSON object. The app runs Claude Code; tests use fakes.
public protocol ClaudeRunning: Sendable {
    /// Runs `call` and returns the JSON object (as UTF-8 data) that matches its schema.
    func run(_ call: ClaudeCall) async throws -> Data
}

/// Runs the owner's installed Claude Code CLI (`claude -p`), which uses their Claude login rather than an API key.
public struct ClaudeCodeRunner: ClaudeRunning {
    /// The environment variable that points at a `claude` binary, checked before the usual install places.
    public static let pathOverrideVariable = "LECTERN_CLAUDE_PATH"

    private let environment: [String: String]
    private let workingDirectory: URL

    /// Creates a runner. `workingDirectory` should be an empty folder so no project `CLAUDE.md` is read; the default is in Caches.
    public init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        workingDirectory: URL = ClaudeCodeRunner.defaultWorkingDirectory
    ) {
        self.environment = environment
        self.workingDirectory = workingDirectory
    }

    /// `~/Library/Caches/Lectern/claude-cwd`, an empty folder to run Claude Code in.
    public static var defaultWorkingDirectory: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return caches.appending(path: "Lectern/claude-cwd", directoryHint: .isDirectory)
    }

    /// The `claude` binary: `LECTERN_CLAUDE_PATH`, then Homebrew, `/usr/local/bin`, `~/.local/bin`, and `~/.claude/local`. PATH isn't used, since an app opened from Finder gets a short one.
    public static func locate(
        environment: [String: String],
        home: String = NSHomeDirectory(),
        isExecutable: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }
    ) -> URL? {
        var candidates: [String] = []
        if let override = environment[pathOverrideVariable], !override.isEmpty {
            candidates.append((override as NSString).expandingTildeInPath)
        }
        candidates += [
            "/opt/homebrew/bin/claude",
            "/usr/local/bin/claude",
            home + "/.local/bin/claude",
            home + "/.claude/local/claude",
        ]
        return candidates.first(where: isExecutable).map { URL(filePath: $0) }
    }

    /// The command-line arguments for `call`. The prompt itself goes on stdin, not here.
    public static func arguments(for call: ClaudeCall) -> [String] {
        [
            "-p",
            "--model", call.model.cliAlias,
            "--effort", call.effort.rawValue,
            "--tools", "",
            "--no-session-persistence",
            "--setting-sources", "",
            "--strict-mcp-config",
            "--output-format", "json",
            "--system-prompt", call.systemPrompt,
            "--json-schema", call.schema,
        ]
    }

    /// Runs Claude Code with `call`. Cancelling the task or passing the timeout stops the process.
    public func run(_ call: ClaudeCall) async throws -> Data {
        guard let binary = Self.locate(environment: environment) else { throw ClaudeError.notInstalled }
        try? FileManager.default.createDirectory(at: workingDirectory, withIntermediateDirectories: true)

        let child = ClaudeChild(
            binary: binary,
            arguments: Self.arguments(for: call),
            environment: environment,
            workingDirectory: workingDirectory
        )
        let finished = try await child.run(stdin: Data(call.prompt.utf8), timeout: call.timeout)
        return try ClaudeReply.interpret(stdout: finished.stdout, stderr: finished.stderr, status: finished.status)
    }
}

/// Reads Claude Code's `--output-format json` reply.
public enum ClaudeReply {
    /// Turns a finished run into the reply's JSON object, or the matching `ClaudeError`.
    public static func interpret(stdout: Data, stderr: Data, status: Int32) throws -> Data {
        let errorText = String(decoding: stderr, as: UTF8.self)
        let envelope = try? JSONSerialization.jsonObject(with: stdout) as? [String: Any]

        if let envelope, envelope["is_error"] as? Bool == true {
            let result = envelope["result"] as? String ?? ""
            if mentionsSignIn(result) || mentionsSignIn(errorText) { throw ClaudeError.notSignedIn }
            throw ClaudeError.failed(exitCode: status == 0 ? 1 : status)
        }
        if status != 0 {
            let outText = String(decoding: stdout, as: UTF8.self)
            if mentionsSignIn(errorText) || mentionsSignIn(outText) { throw ClaudeError.notSignedIn }
            throw ClaudeError.failed(exitCode: status)
        }
        guard let envelope else { throw ClaudeError.unreadableReply }
        return try structuredObject(in: envelope)
    }

    /// The `structured_output` object, or else the JSON object written in `result`.
    static func structuredObject(in envelope: [String: Any]) throws -> Data {
        if let structured = envelope["structured_output"] as? [String: Any],
           let data = try? JSONSerialization.data(withJSONObject: structured) {
            return data
        }
        if let result = envelope["result"] as? String, let data = jsonObject(in: result) {
            return data
        }
        throw ClaudeError.unreadableReply
    }

    /// The JSON object in `text`, allowing a Markdown code fence or words around it.
    static func jsonObject(in text: String) -> Data? {
        guard let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close else { return nil }
        let data = Data(text[open...close].utf8)
        guard (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else { return nil }
        return data
    }

    /// Whether `text` reads like a missing or expired Claude login.
    static func mentionsSignIn(_ text: String) -> Bool {
        let lowered = text.lowercased()
        let phrases = [
            "not logged in", "log in", "login", "logged out", "sign in", "signed out",
            "authenticat", "unauthorized", "oauth", "invalid api key", "credential", "401",
        ]
        return phrases.contains { lowered.contains($0) }
    }
}

// MARK: - Process plumbing

/// What a finished child process left behind.
struct FinishedRun: Sendable {
    var status: Int32
    var stdout: Data
    var stderr: Data
}

/// One run of the `claude` binary, stoppable from any thread.
final class ClaudeChild: @unchecked Sendable {
    private let process = Process()
    private let lock = NSLock()
    private var started = false
    private var stopRequested = false
    private let exited = Latch()

    init(binary: URL, arguments: [String], environment: [String: String], workingDirectory: URL) {
        process.executableURL = binary
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = workingDirectory
    }

    /// Feeds `stdin`, reads both outputs at once, and waits for the end. Stops the process on timeout or cancellation.
    func run(stdin: Data, timeout: TimeInterval) async throws -> FinishedRun {
        let input = Pipe(), output = Pipe(), errors = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        process.terminationHandler = { [exited] _ in exited.open() }

        let (ending, out, err) = try await withTaskCancellationHandler {
            try launch()
            let out = Collector(output.fileHandleForReading)
            let err = Collector(errors.fileHandleForReading)
            Self.feed(stdin, to: input.fileHandleForWriting)
            let ending = await Self.race(timeout: timeout) { [exited] in
                await exited.wait()
                await out.done.wait()
                await err.done.wait()
            }
            return (ending, out, err)
        } onCancel: {
            stop()
        }

        switch ending {
        case .finished where !Task.isCancelled:
            return FinishedRun(status: process.terminationStatus, stdout: out.data, stderr: err.data)
        case .timedOut where !Task.isCancelled:
            stop()
            await exited.waitIgnoringCancellation()
            throw ClaudeError.timedOut
        default:
            stop()
            await exited.waitIgnoringCancellation()
            throw CancellationError()
        }
    }

    private enum Ending: Sendable { case finished, timedOut, cancelled }

    /// Waits for `work`, the timeout, or cancellation, whichever comes first.
    private static func race(timeout: TimeInterval, _ work: @escaping @Sendable () async -> Void) async -> Ending {
        await withTaskGroup(of: Ending.self) { group in
            group.addTask {
                await work()
                return .finished
            }
            group.addTask {
                do {
                    try await Task.sleep(for: .seconds(timeout))
                    return .timedOut
                } catch {
                    return .cancelled
                }
            }
            let first = await group.next() ?? .cancelled
            group.cancelAll()
            return first
        }
    }

    private func launch() throws {
        lock.lock()
        defer { lock.unlock() }
        if stopRequested { throw CancellationError() }
        do {
            try process.run()
        } catch {
            throw ClaudeError.notInstalled
        }
        started = true
    }

    /// Sends SIGTERM, then SIGKILL after 3 s if the process is still running.
    func stop() {
        lock.lock()
        stopRequested = true
        let running = started && !exited.isOpen
        lock.unlock()
        guard running else { return }
        let pid = process.processIdentifier
        kill(pid, SIGTERM)
        DispatchQueue.global().asyncAfter(deadline: .now() + 3) { [exited] in
            if !exited.isOpen { kill(pid, SIGKILL) }
        }
    }

    /// Writes `data` on its own thread, then closes the pipe so the child sees the end of its input.
    private static func feed(_ data: Data, to handle: FileHandle) {
        // A child that exits early closes its end; without this flag, the write would kill the app with SIGPIPE.
        _ = fcntl(handle.fileDescriptor, F_SETNOSIGPIPE, 1)
        Thread.detachNewThread {
            try? handle.write(contentsOf: data)
            try? handle.close()
        }
    }

    /// Reads one pipe to its end on its own thread.
    private final class Collector: @unchecked Sendable {
        let done = Latch()
        private(set) var data = Data()

        init(_ handle: FileHandle) {
            Thread.detachNewThread { [self] in
                data = (try? handle.readToEnd()) ?? Data()
                done.open()
            }
        }
    }
}

/// A one-way gate: waiters resume once `open()` has been called.
final class Latch: @unchecked Sendable {
    private let lock = NSLock()
    private var opened = false
    private var nextID = 0
    private var waiters: [Int: CheckedContinuation<Void, Never>] = [:]

    var isOpen: Bool {
        lock.lock()
        defer { lock.unlock() }
        return opened
    }

    func open() {
        lock.lock()
        opened = true
        let waiting = waiters.values
        waiters = [:]
        lock.unlock()
        waiting.forEach { $0.resume() }
    }

    /// Returns once the latch is open, or early when the task is cancelled.
    func wait() async {
        let id = lock.withLock {
            defer { nextID += 1 }
            return nextID
        }
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                lock.lock()
                if opened || Task.isCancelled {
                    lock.unlock()
                    continuation.resume()
                } else {
                    waiters[id] = continuation
                    lock.unlock()
                }
            }
        } onCancel: {
            lock.lock()
            let waiting = waiters.removeValue(forKey: id)
            lock.unlock()
            waiting?.resume()
        }
    }

    /// Returns once the latch is open, even in a cancelled task.
    func waitIgnoringCancellation() async {
        await Task.detached { [self] in await wait() }.value
    }
}
