import AppKit
import SwiftUI

/// The mini player's panel choice: slides or camera, saved in UserDefaults and shared by every recording.
enum MiniPlayerChoice {
    /// The UserDefaults key for the saved panel.
    static let key = "miniPlayerPanel"
    /// The panels a mini player can show, in menu order. Whiteboard isn't video, so it isn't one.
    static let panels: [PanelKind] = [.slides, .camera]

    /// The saved panel, or slides when none is saved or the saved one isn't a choice.
    static func restore(from defaults: UserDefaults = .standard) -> PanelKind {
        guard let raw = defaults.string(forKey: key), let panel = PanelKind(rawValue: raw), panels.contains(panel) else {
            return .slides
        }
        return panel
    }

    /// Saves the panel the viewer chose.
    static func save(_ panel: PanelKind, to defaults: UserDefaults = .standard) {
        defaults.set(panel.rawValue, forKey: key)
    }

    /// The panel to show: the choice when the recording has it, else the first video panel it has, or nil when it has neither.
    static func panel(for choice: PanelKind, available: Set<PanelKind>) -> PanelKind? {
        if panels.contains(choice), available.contains(choice) { return choice }
        return panels.first { available.contains($0) }
    }

    /// The crop a panel shows. Whiteboard has no crop.
    static func region(_ panel: PanelKind, in regions: PanelRegions) -> PanelRegion? {
        switch panel {
        case .camera: regions.camera
        case .slides: regions.slides
        case .whiteboard: nil
        }
    }
}

/// The floating mini player: one panel of the shared video in a small window that stays above other windows.
/// One mini player is open at a time. It belongs to the player window that opened it and closes with that window.
@MainActor
final class MiniPlayerWindow {
    static let shared = MiniPlayerWindow()

    /// The width of the mini player's window.
    private static let width: CGFloat = 480
    /// The height of the play and panel bar under the video.
    static let barHeight: CGFloat = 40
    /// The gap between the window and the screen's top right corner.
    private static let margin: CGFloat = 24

    private var window: NSPanel?
    /// The player whose video the mini player shows. Weak, so the window never keeps a closed player alive.
    private weak var model: PlayerModel?

    /// Opens the mini player for this player, or closes it when it already shows this player.
    func toggle(for model: PlayerModel) {
        if self.model === model, window?.isVisible == true {
            hide()
        } else {
            show(model)
        }
    }

    /// Opens the mini player for this player in the top right corner, replacing any other.
    func show(_ model: PlayerModel) {
        hide()
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.title = model.title
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .black
        panel.contentView = NSHostingView(rootView: MiniPlayerView(model: model))
        window = panel
        self.model = model
        fit(to: MiniPlayerChoice.restore())
        if let visible = NSScreen.main?.visibleFrame {
            panel.setFrameTopLeftPoint(NSPoint(x: visible.maxX - panel.frame.width - Self.margin, y: visible.maxY - Self.margin))
        }
        panel.orderFront(nil)
    }

    /// Closes the mini player when it belongs to this player, as the player window closes.
    func close(for model: PlayerModel) {
        if self.model === model { hide() }
    }

    /// Sizes the window to the shape of the panel it shows, so each crop fits without bars.
    func fit(to choice: PanelKind) {
        guard let window, let model else { return }
        let shown = MiniPlayerChoice.panel(for: choice, available: model.availablePanels)
        let aspect = shown.flatMap { MiniPlayerChoice.region($0, in: model.regions)?.aspect } ?? 16.0 / 9.0
        window.setContentSize(NSSize(width: Self.width, height: Self.width / CGFloat(aspect) + Self.barHeight))
    }

    private func hide() {
        window?.close()
        window = nil
        model = nil
    }
}

/// The mini player's contents: the chosen panel of the video, with play or pause and a panel menu under it.
struct MiniPlayerView: View {
    let model: PlayerModel
    /// The panel the viewer chose. It stays chosen when this recording lacks it, and the first panel it has shows instead.
    @State private var choice = MiniPlayerChoice.restore()

    var body: some View {
        let shown = MiniPlayerChoice.panel(for: choice, available: model.availablePanels)
        VStack(spacing: 0) {
            ZStack {
                Color.black
                if let shown, let region = MiniPlayerChoice.region(shown, in: model.regions) {
                    CroppedVideoView(player: model.player, region: region, onFirstFrame: {})
                        .aspectRatio(CGFloat(region.aspect), contentMode: .fit)
                }
            }
            HStack(spacing: 12) {
                Button(action: model.togglePlaying) {
                    Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                }
                .accessibilityLabel(model.isPlaying ? "Pause" : "Play")
                .help(model.isPlaying ? "Pause" : "Play")
                Spacer()
                Menu(shown?.title ?? "Panel") {
                    Picker("Panel", selection: $choice) {
                        ForEach(MiniPlayerChoice.panels.filter { model.availablePanels.contains($0) }) { panel in
                            Text(panel.title).tag(panel)
                        }
                    }
                    .pickerStyle(.inline)
                }
                .fixedSize()
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 12)
            .frame(height: MiniPlayerWindow.barHeight)
        }
        .onChange(of: choice) { _, new in
            MiniPlayerChoice.save(new)
            MiniPlayerWindow.shared.fit(to: new)
        }
    }
}
