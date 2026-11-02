/// Why a discovery pass stopped. Messages never include URLs, keys, or tokens, because the job queue stores error text as is.
public enum LeccapDiscoveryError: Error, Sendable, Equatable {
    /// The session has expired. The pass stopped at that response; sign in again, then retry.
    case sessionExpired
    /// A Canvas or Leccap request failed. The cause is dropped because it can carry a URL.
    case requestFailed
    /// A response could not be read. `step` names the call, such as `site page`, and is never a URL.
    case unexpectedResponse(step: String)
    /// A store call failed. The cause is dropped because it can carry SQL or values.
    case storageFailed
}
