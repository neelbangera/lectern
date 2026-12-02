/// A Claude model the owner can pick in Settings. The raw value is stored in UserDefaults.
public enum ClaudeModel: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
    case haiku
    case sonnet
    case opus
    case fable

    /// The model used to grade answers unless the owner picks another.
    public static let defaultGrading: ClaudeModel = .sonnet
    /// The model used to write questions unless the owner picks another.
    public static let defaultWriting: ClaudeModel = .opus

    /// The stable id, the same as the raw value.
    public var id: String { rawValue }

    /// The alias passed to `claude --model`.
    public var cliAlias: String { rawValue }

    /// A short name with a hint for the Settings picker, such as "Sonnet: balanced".
    public var displayName: String {
        switch self {
        case .haiku: "Haiku: fastest"
        case .sonnet: "Sonnet: balanced"
        case .opus: "Opus: most careful"
        case .fable: "Fable: most capable, slowest"
        }
    }
}

/// How hard Claude thinks before replying, passed to `claude --effort`.
public enum ClaudeEffort: String, Codable, Sendable, Hashable, CaseIterable {
    case low
    case medium
    case high
}
