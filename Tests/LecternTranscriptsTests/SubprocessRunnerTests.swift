import Foundation
import Testing
@testable import LecternTranscripts

// These use /bin/ls and /bin/sleep only, so the runner is tested without ffmpeg or Parakeet.

@Test func exitStatusAndStderrAreReturned() async throws {
    let end = try await SubprocessRunner().run(
        URL(fileURLWithPath: "/bin/ls"),
        arguments: ["/made-up/path/that/does/not/exist"],
        timeout: 10
    )

    guard case .exited(let status, let stderr) = end else {
        Issue.record("expected the process to exit, got \(end)")
        return
    }
    #expect(status != 0)
    #expect(stderr.contains("No such file or directory"))
}

@Test func processPastItsTimeLimitIsStopped() async throws {
    // Pauses while the Mac sleeps, which would otherwise count against the limit.
    let clock = SuspendingClock()
    let started = clock.now

    let end = try await SubprocessRunner().run(
        URL(fileURLWithPath: "/bin/sleep"),
        arguments: ["30"],
        timeout: 0.2
    )

    #expect(end == .timedOut)
    #expect(clock.now - started < .seconds(10))
}
