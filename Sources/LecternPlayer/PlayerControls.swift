import SwiftUI

/// Play, skip, seek, speed, and panel toggles, with the keyboard shortcuts on the same buttons.
struct PlayerControls: View {
    /// Seconds moved by the skip buttons and arrow keys.
    private static let skip = 10.0

    let model: PlayerModel
    /// The seek bar's position while it's being dragged.
    @State private var dragPosition: Double?

    var body: some View {
        HStack(spacing: 12) {
            Button("Back 10 seconds", systemImage: "gobackward.10") { model.skip(by: -Self.skip) }
                .keyboardShortcut(.leftArrow, modifiers: [])
            Button(
                model.isPlaying ? "Pause" : "Play",
                systemImage: model.isPlaying ? "pause.fill" : "play.fill",
                action: model.togglePlaying
            )
            .keyboardShortcut(.space, modifiers: [])
            .frame(width: 24)
            Button("Forward 10 seconds", systemImage: "goforward.10") { model.skip(by: Self.skip) }
                .keyboardShortcut(.rightArrow, modifiers: [])

            Text(clockText(dragPosition ?? model.currentTime))
                .monospacedDigit()
            seekBar
            Text(clockText(model.duration))
                .monospacedDigit()
                .foregroundStyle(.secondary)

            Menu(speedText(model.speed)) {
                ForEach(PlayerModel.speeds, id: \.self) { speed in
                    Button(speedText(speed)) { model.setSpeed(speed) }
                }
            }
            .fixedSize()

            ForEach(Array(PanelKind.allCases.enumerated()), id: \.element) { number, panel in
                Toggle(panel.title, isOn: visibility(of: panel))
                    .toggleStyle(.button)
                    .keyboardShortcut(KeyEquivalent(Character(String(number + 1))), modifiers: [])
                    .disabled(!model.availablePanels.contains(panel))
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var seekBar: some View {
        Slider(
            value: Binding(
                get: { dragPosition ?? model.currentTime },
                set: { dragPosition = $0 }
            ),
            in: 0...max(model.duration, 1),
            onEditingChanged: { dragging in
                if !dragging, let dragPosition {
                    model.seek(to: dragPosition)
                    self.dragPosition = nil
                }
            }
        )
        .disabled(model.duration == 0)
    }

    private func visibility(of panel: PanelKind) -> Binding<Bool> {
        Binding(
            get: { model.availablePanels.contains(panel) && model.layout.visible.contains(panel) },
            set: { _ in model.layout.toggle(panel) }
        )
    }

    private func speedText(_ speed: Float) -> String {
        speed.formatted(.number.precision(.fractionLength(0...2))) + "×"
    }
}
