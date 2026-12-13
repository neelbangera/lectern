import Foundation
import Testing
@testable import LecternQuiz

@Suite("Claude Code runner")
struct ClaudeCodeRunnerTests {
    @Test("arguments match the verified invocation and leave the prompt for stdin")
    func arguments() {
        let call = ClaudeCall(
            prompt: "secret prompt",
            systemPrompt: "rules",
            schema: #"{"type":"object"}"#,
            model: .sonnet,
            effort: .low,
            timeout: 90
        )
        #expect(ClaudeCodeRunner.arguments(for: call) == [
            "-p",
            "--model", "sonnet",
            "--effort", "low",
            "--tools", "",
            "--no-session-persistence",
            "--setting-sources", "",
            "--strict-mcp-config",
            "--output-format", "json",
            "--system-prompt", "rules",
            "--json-schema", #"{"type":"object"}"#,
        ])
        #expect(!ClaudeCodeRunner.arguments(for: call).contains("secret prompt"))
    }

    @Test("the environment override comes first, then the fixed install places in order")
    func lookupOrder() {
        let everything: (String) -> Bool = { _ in true }
        #expect(ClaudeCodeRunner.locate(environment: ["LECTERN_CLAUDE_PATH": "/x/claude"], home: "/h", isExecutable: everything)
            == URL(filePath: "/x/claude"))
        #expect(ClaudeCodeRunner.locate(environment: [:], home: "/h", isExecutable: everything)
            == URL(filePath: "/opt/homebrew/bin/claude"))

        let onlyHomeLocal: (String) -> Bool = { $0 == "/h/.claude/local/claude" }
        #expect(ClaudeCodeRunner.locate(environment: ["LECTERN_CLAUDE_PATH": "/missing"], home: "/h", isExecutable: onlyHomeLocal)
            == URL(filePath: "/h/.claude/local/claude"))

        var checked: [String] = []
        _ = ClaudeCodeRunner.locate(environment: ["PATH": "/somewhere"], home: "/h") { checked.append($0); return false }
        #expect(checked == [
            "/opt/homebrew/bin/claude", "/usr/local/bin/claude", "/h/.local/bin/claude", "/h/.claude/local/claude",
        ])
    }

    @Test("the override finds a real executable on disk")
    func lookupOnDisk() throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = try writeFakeClaude("exit 0", in: folder)
        #expect(ClaudeCodeRunner.locate(environment: ["LECTERN_CLAUDE_PATH": script.path]) == script)
    }

    @Test("no binary anywhere means not installed")
    func notInstalled() async {
        let runner = ClaudeCodeRunner(environment: ["LECTERN_CLAUDE_PATH": "/nonexistent/claude", "HOME": "/nonexistent"])
        // The fixed places may hold a real claude on this Mac, so only check the error when none is found.
        if ClaudeCodeRunner.locate(environment: [:], home: NSHomeDirectory()) == nil {
            await #expect(throws: ClaudeError.notInstalled) { try await runner.run(sampleCall()) }
        }
        #expect(ClaudeCodeRunner.locate(environment: [:], home: "/h", isExecutable: { _ in false }) == nil)
    }

    @Test("a fake claude gets the whole prompt on stdin, runs in the empty folder, and its reply is read")
    func successfulRun() async throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = try writeFakeClaude("""
        cat > "$STDIN_COPY"
        pwd -P > "$CWD_COPY"
        printf '%s' '{"type":"result","subtype":"success","is_error":false,"result":"","structured_output":{"verdict":"partial","feedback":"Close."}}'
        """, in: folder)
        let workingDirectory = folder.appending(path: "cwd")
        var environment = ProcessInfo.processInfo.environment
        environment["LECTERN_CLAUDE_PATH"] = script.path
        environment["STDIN_COPY"] = folder.appending(path: "stdin.txt").path
        environment["CWD_COPY"] = folder.appending(path: "cwd.txt").path
        let runner = ClaudeCodeRunner(environment: environment, workingDirectory: workingDirectory)

        // Two megabytes: far past a pipe's buffer, so stdin and stdout must flow at the same time.
        var call = sampleCall()
        call.prompt = String(repeating: "made-up transcript line\n", count: 90_000)
        let reply = try await runner.run(call)

        let object = try #require(try JSONSerialization.jsonObject(with: reply) as? [String: String])
        #expect(object == ["verdict": "partial", "feedback": "Close."])
        let copied = try String(contentsOf: folder.appending(path: "stdin.txt"), encoding: .utf8)
        #expect(copied == call.prompt)
        let cwd = try String(contentsOf: folder.appending(path: "cwd.txt"), encoding: .utf8)
        #expect(cwd.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("/cwd"))
    }

    @Test("an exit with login wording in stderr means not signed in; other exits keep their code")
    func failingRuns() async throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }

        let signedOut = try writeFakeClaude("cat > /dev/null; echo 'Invalid API key · Please run /login' >&2; exit 1", in: folder)
        await #expect(throws: ClaudeError.notSignedIn) {
            try await ClaudeCodeRunner(environment: ["LECTERN_CLAUDE_PATH": signedOut.path], workingDirectory: folder).run(sampleCall())
        }

        let broken = try writeFakeClaude("cat > /dev/null; echo 'boom' >&2; exit 3", in: folder)
        await #expect(throws: ClaudeError.failed(exitCode: 3)) {
            try await ClaudeCodeRunner(environment: ["LECTERN_CLAUDE_PATH": broken.path], workingDirectory: folder).run(sampleCall())
        }
    }

    @Test("the timeout kills the process")
    func timeoutKills() async throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let pidFile = folder.appending(path: "pid")
        let script = try writeFakeClaude("echo $$ > \"$PID_FILE\"\nexec /bin/sleep 30", in: folder)
        let runner = ClaudeCodeRunner(
            environment: ["LECTERN_CLAUDE_PATH": script.path, "PID_FILE": pidFile.path],
            workingDirectory: folder
        )

        let started = Date()
        await #expect(throws: ClaudeError.timedOut) { try await runner.run(sampleCall(timeout: 1)) }
        #expect(Date().timeIntervalSince(started) < 10)
        let pid = try #require(Int32(String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(!processExists(pid))
    }

    @Test("a process that ignores SIGTERM is killed with SIGKILL")
    func timeoutEscalates() async throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let pidFile = folder.appending(path: "pid")
        let script = try writeFakeClaude("trap '' TERM\necho $$ > \"$PID_FILE\"\nexec /bin/sleep 30", in: folder)
        let runner = ClaudeCodeRunner(
            environment: ["LECTERN_CLAUDE_PATH": script.path, "PID_FILE": pidFile.path],
            workingDirectory: folder
        )

        await #expect(throws: ClaudeError.timedOut) { try await runner.run(sampleCall(timeout: 1)) }
        let pid = try #require(Int32(String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(!processExists(pid))
    }

    @Test("cancelling the task kills the process")
    func cancellationKills() async throws {
        let folder = try makeTemporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let pidFile = folder.appending(path: "pid")
        let script = try writeFakeClaude("echo $$ > \"$PID_FILE\"\nexec /bin/sleep 30", in: folder)
        let runner = ClaudeCodeRunner(
            environment: ["LECTERN_CLAUDE_PATH": script.path, "PID_FILE": pidFile.path],
            workingDirectory: folder
        )

        let task = Task { try await runner.run(sampleCall(timeout: 60)) }
        var pid: Int32?
        for _ in 0..<100 where pid == nil {
            try await Task.sleep(for: .milliseconds(50))
            pid = (try? String(contentsOf: pidFile, encoding: .utf8)).flatMap { Int32($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        let running = try #require(pid)
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(!processExists(running))
    }
}

@Suite("Claude reply")
struct ClaudeReplyTests {
    private func interpret(_ stdout: String, stderr: String = "", status: Int32 = 0) throws -> [String: Any] {
        let data = try ClaudeReply.interpret(stdout: Data(stdout.utf8), stderr: Data(stderr.utf8), status: status)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test("structured_output is preferred")
    func structured() throws {
        let object = try interpret(#"{"type":"result","subtype":"success","is_error":false,"result":"{\"a\":1}","structured_output":{"a":2}}"#)
        #expect(object["a"] as? Int == 2)
    }

    @Test("without structured_output, the JSON in result is used, even inside a code fence")
    func resultFallback() throws {
        let plain = try interpret(#"{"type":"result","subtype":"success","is_error":false,"result":"{\"a\":1}"}"#)
        #expect(plain["a"] as? Int == 1)
        let fenced = try interpret(#"{"type":"result","is_error":false,"result":"Here:\n```json\n{\"a\":3}\n```"}"#)
        #expect(fenced["a"] as? Int == 3)
    }

    @Test("is_error with login wording means not signed in; otherwise it failed")
    func isError() {
        #expect(throws: ClaudeError.notSignedIn) {
            try interpret(#"{"type":"result","is_error":true,"result":"Not logged in · Please run /login"}"#, status: 1)
        }
        #expect(throws: ClaudeError.failed(exitCode: 1)) {
            try interpret(#"{"type":"result","is_error":true,"result":"Overloaded"}"#)
        }
    }

    @Test("garbage, or a reply without any JSON object, can't be read")
    func garbage() {
        #expect(throws: ClaudeError.unreadableReply) { try interpret("not json at all") }
        #expect(throws: ClaudeError.unreadableReply) {
            try interpret(#"{"type":"result","is_error":false,"result":"Sorry, no JSON."}"#)
        }
        #expect(throws: ClaudeError.unreadableReply) {
            try interpret(#"{"type":"result","is_error":false,"result":"{broken"}"#)
        }
    }

    @Test("a non-zero exit keeps its code unless the output mentions logging in")
    func exitCodes() {
        #expect(throws: ClaudeError.failed(exitCode: 2)) { try interpret("", stderr: "something broke", status: 2) }
        #expect(throws: ClaudeError.notSignedIn) { try interpret("", stderr: "OAuth token has expired", status: 1) }
    }

    @Test("every error has fixed, plain text")
    func errorText() {
        let errors: [ClaudeError] = [.notInstalled, .notSignedIn, .failed(exitCode: 7), .timedOut, .unreadableReply]
        for error in errors {
            #expect(!(error.errorDescription ?? "").isEmpty)
        }
        #expect(ClaudeError.failed(exitCode: 7).errorDescription?.contains("7") == true)
    }
}

@Suite("Claude model")
struct ClaudeModelTests {
    @Test("aliases, names, defaults, and storage")
    func model() throws {
        #expect(ClaudeModel.allCases.map(\.cliAlias) == ["haiku", "sonnet", "opus", "fable"])
        #expect(ClaudeModel.haiku.displayName == "Haiku: fastest")
        #expect(ClaudeModel.sonnet.displayName == "Sonnet: balanced")
        #expect(ClaudeModel.opus.displayName == "Opus: most careful")
        #expect(ClaudeModel.defaultGrading == .sonnet)
        #expect(ClaudeModel.defaultWriting == .opus)
        #expect(ClaudeEffort.allCases.map(\.cliValue) == ["low", "medium", "high", "xhigh", "max"])
        #expect(ClaudeEffort.defaultGrading == .low)
        #expect(ClaudeEffort.defaultWriting == .high)
        #expect(ClaudeChoice.defaultGrading == ClaudeChoice(model: .sonnet, effort: .low))
        #expect(ClaudeChoice.defaultWriting == ClaudeChoice(model: .opus, effort: .high))
        #expect(ClaudeModel(rawValue: "opus") == .opus)
        let data = try JSONEncoder().encode([ClaudeModel.fable])
        #expect(try JSONDecoder().decode([ClaudeModel].self, from: data) == [.fable])
    }
}
