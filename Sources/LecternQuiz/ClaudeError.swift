import Foundation

/// Why a Claude Code call failed. The messages are fixed, plain, and never repeat the prompt.
public enum ClaudeError: Error, Sendable, Hashable, LocalizedError {
    /// No `claude` binary was found in the usual install places.
    case notInstalled
    /// Claude Code is installed but not signed in, or its login expired.
    case notSignedIn
    /// Claude Code ended with an error and this exit code.
    case failed(exitCode: Int32)
    /// Claude didn't reply within the time limit; the process was stopped.
    case timedOut
    /// Claude replied, but not with the JSON that was asked for.
    case unreadableReply

    /// The message shown to the viewer.
    public var errorDescription: String? {
        switch self {
        case .notInstalled:
            "Claude Code isn't installed. Install it from claude.com/claude-code, then try again."
        case .notSignedIn:
            "Claude Code isn't signed in. Open Terminal, run claude, and sign in, then try again."
        case .failed(let exitCode):
            "Claude Code stopped with an error (exit code \(exitCode)). Try again in a moment."
        case .timedOut:
            "Claude took too long to reply. Try again."
        case .unreadableReply:
            "Claude's reply couldn't be read. Try again."
        }
    }
}
