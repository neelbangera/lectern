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

/// How hard Claude thinks before replying, passed to `claude --effort`. The owner picks one for grading and one for writing questions. The raw value is stored in UserDefaults.
public enum ClaudeEffort: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
    case low
    case medium
    case high
    case xhigh
    case max

    /// Grading favors speed: the viewer is waiting.
    public static let defaultGrading: ClaudeEffort = .low
    /// Writing questions favors care over speed.
    public static let defaultWriting: ClaudeEffort = .high

    /// The stable id, the same as the raw value.
    public var id: String { rawValue }

    /// The level passed to `claude --effort`.
    public var cliValue: String { rawValue }

    /// A short name with a hint for the Settings picker, such as "Low: fastest".
    public var displayName: String {
        switch self {
        case .low: "Low: fastest"
        case .medium: "Medium"
        case .high: "High"
        case .xhigh: "Extra high"
        case .max: "Max: slowest"
        }
    }
}

/// A model and how hard it thinks: what Settings names for grading, and for writing questions.
public struct ClaudeChoice: Sendable, Hashable {
    /// The model.
    public var model: ClaudeModel
    /// Its thinking effort.
    public var effort: ClaudeEffort

    /// Creates a choice.
    public init(model: ClaudeModel, effort: ClaudeEffort) {
        self.model = model
        self.effort = effort
    }

    /// Sonnet at low effort, unless the owner picks otherwise.
    public static let defaultGrading = ClaudeChoice(model: .defaultGrading, effort: .defaultGrading)
    /// Opus at high effort, unless the owner picks otherwise.
    public static let defaultWriting = ClaudeChoice(model: .defaultWriting, effort: .defaultWriting)
}
