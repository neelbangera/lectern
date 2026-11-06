import SwiftUI

/// How captions look, chosen from the CC menu. Saved once for every recording by `PlayerMemory`.
public struct CaptionStyle: Codable, Sendable, Hashable {
    /// Text size, relative to the size that suits the panel's width.
    public enum Size: String, Codable, Sendable, CaseIterable, Identifiable {
        case small, medium, large, extraLarge

        public var id: Self { self }

        var title: String {
            switch self {
            case .small: "Small"
            case .medium: "Medium"
            case .large: "Large"
            case .extraLarge: "Extra Large"
            }
        }

        var scale: CGFloat {
            switch self {
            case .small: 0.75
            case .medium: 1
            case .large: 1.3
            case .extraLarge: 1.65
            }
        }
    }

    /// Typeface family.
    public enum Typeface: String, Codable, Sendable, CaseIterable, Identifiable {
        case system, rounded, serif, monospaced

        public var id: Self { self }

        var title: String {
            switch self {
            case .system: "System"
            case .rounded: "Rounded"
            case .serif: "Serif"
            case .monospaced: "Monospaced"
            }
        }

        var design: Font.Design {
            switch self {
            case .system: .default
            case .rounded: .rounded
            case .serif: .serif
            case .monospaced: .monospaced
            }
        }
    }

    /// Text color.
    public enum TextColor: String, Codable, Sendable, CaseIterable, Identifiable {
        case white, yellow, cyan, green

        public var id: Self { self }

        var title: String { rawValue.capitalized }

        var color: Color {
            switch self {
            case .white: .white
            case .yellow: .yellow
            case .cyan: .cyan
            case .green: .green
            }
        }
    }

    /// What sits behind the text. Without a box, a dark outline keeps the text readable.
    public enum Background: String, Codable, Sendable, CaseIterable, Identifiable {
        case solid, translucent, none

        public var id: Self { self }

        var title: String {
            switch self {
            case .solid: "Dark Box"
            case .translucent: "See-Through Box"
            case .none: "No Box"
            }
        }

        var opacity: Double {
            switch self {
            case .solid: 0.85
            case .translucent: 0.5
            case .none: 0
            }
        }
    }

    /// Where the captions sit on the big panel.
    public enum Position: String, Codable, Sendable, CaseIterable, Identifiable {
        case bottom, top

        public var id: Self { self }

        var title: String { rawValue.capitalized }
    }

    /// Whether captions show at all.
    public var isOn = true
    public var size = Size.medium
    public var typeface = Typeface.system
    public var bold = false
    public var textColor = TextColor.white
    public var background = Background.solid
    public var position = Position.bottom

    /// The default style: on, medium white system text in a dark box at the bottom.
    public init() {}

    /// Point size for a panel of the given width.
    func pointSize(forWidth width: CGFloat) -> CGFloat {
        min(max(width / 40, 14), 26) * size.scale
    }
}
