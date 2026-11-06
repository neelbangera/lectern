import CoreGraphics

/// One of the views a lecture can show.
public enum PanelKind: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
    case camera, slides, whiteboard

    public var id: Self { self }

    /// Name shown on the panel and its toggle.
    public var title: String {
        switch self {
        case .camera: "Camera"
        case .slides: "Slides"
        case .whiteboard: "Whiteboard"
        }
    }
}

/// How the player window is arranged: which panels show, which one is big, and where the dividers sit.
public struct PlayerLayout: Codable, Sendable, Hashable {
    /// Width of the gap between panels, which is also the divider.
    static let gap: CGFloat = 6
    /// The range each divider can move through, as a share of its space.
    static let shares: ClosedRange<Double> = 0.15...0.85

    /// Panels the viewer wants shown.
    public var visible: Set<PanelKind> = Set(PanelKind.allCases)
    /// The panel to show large.
    public var big: PanelKind = .slides
    /// The big panel's share of the width left of the transcript.
    public var bigShare: Double = 0.68
    /// The upper side panel's share of the height, with two side panels.
    public var sideShare: Double = 0.5
    /// The transcript's share of the window width.
    public var transcriptShare: Double = 0.26

    /// Creates the default layout.
    public init() {}

    /// Shows or hides a panel.
    public mutating func toggle(_ panel: PanelKind) {
        if visible.contains(panel) {
            visible.remove(panel)
        } else {
            visible.insert(panel)
        }
    }

    /// Where everything goes in a window area of the given size. `available` is the panels this recording has. A hidden transcript gives its width to the panels, unless no panel shows.
    func frames(in size: CGSize, available: Set<PanelKind>, showsTranscript: Bool = true) -> PlayerFrames {
        let shown = PanelKind.allCases.filter { available.contains($0) && visible.contains($0) }
        guard let first = shown.first else {
            return PlayerFrames(transcript: CGRect(origin: .zero, size: size))
        }

        var frames = PlayerFrames()
        var stageWidth = size.width
        if showsTranscript {
            let transcriptWidth = (size.width * transcriptShare).rounded()
            stageWidth = size.width - transcriptWidth - Self.gap
            frames.transcript = CGRect(x: size.width - transcriptWidth, y: 0, width: transcriptWidth, height: size.height)
            frames.transcriptDivider = CGRect(x: stageWidth, y: 0, width: Self.gap, height: size.height)
        }

        let lead = shown.contains(big) ? big : first
        let side = shown.filter { $0 != lead }
        guard let upper = side.first else {
            frames.panels[lead] = CGRect(x: 0, y: 0, width: stageWidth, height: size.height)
            frames.lead = lead
            return frames
        }

        let leadWidth = (stageWidth * bigShare).rounded()
        let sideX = leadWidth + Self.gap
        let sideWidth = stageWidth - sideX
        frames.panels[lead] = CGRect(x: 0, y: 0, width: leadWidth, height: size.height)
        frames.lead = lead
        frames.bigDivider = CGRect(x: leadWidth, y: 0, width: Self.gap, height: size.height)

        guard let lower = side.dropFirst().first else {
            frames.panels[upper] = CGRect(x: sideX, y: 0, width: sideWidth, height: size.height)
            return frames
        }

        let upperHeight = (size.height * sideShare).rounded()
        let lowerY = upperHeight + Self.gap
        frames.panels[upper] = CGRect(x: sideX, y: 0, width: sideWidth, height: upperHeight)
        frames.panels[lower] = CGRect(x: sideX, y: lowerY, width: sideWidth, height: size.height - lowerY)
        frames.sideDivider = CGRect(x: sideX, y: upperHeight, width: sideWidth, height: Self.gap)
        return frames
    }

    /// Moves the transcript divider to `x` in a window of the given width.
    mutating func dragTranscriptDivider(toX x: CGFloat, width: CGFloat) {
        transcriptShare = Self.clamped(1 - x / width)
    }

    /// Moves the divider beside the big panel to `x`, in a stage of the given width.
    mutating func dragBigDivider(toX x: CGFloat, stageWidth: CGFloat) {
        bigShare = Self.clamped(x / stageWidth)
    }

    /// Moves the divider between the side panels to `y` in a window of the given height.
    mutating func dragSideDivider(toY y: CGFloat, height: CGFloat) {
        sideShare = Self.clamped(y / height)
    }

    private static func clamped(_ share: CGFloat) -> Double {
        min(max(Double(share), shares.lowerBound), shares.upperBound)
    }
}

/// The result of laying out a window: a rectangle per shown panel, the transcript, and the dividers that apply.
struct PlayerFrames: Equatable {
    var panels: [PanelKind: CGRect] = [:]
    /// The panel shown big, which carries the captions. Nil when no panel shows.
    var lead: PanelKind?
    /// The transcript's rectangle, or nil when it's hidden.
    var transcript: CGRect?
    var transcriptDivider: CGRect?
    var bigDivider: CGRect?
    var sideDivider: CGRect?
}
