import AppKit
import SwiftUI

/// Play, skip, seek, speed, volume, focus, and panel toggles, with the keyboard shortcuts on the same buttons.
struct PlayerControls: View {
    /// Seconds moved by the skip buttons and arrow keys.
    private static let skip = 10.0

    let model: PlayerModel
    /// The seek bar's position while it's being dragged.
    @State private var dragPosition: Double?
    /// Whether the volume popover is open.
    @State private var showsVolume = false
    /// Whether the player window is in full screen, for the button's icon.
    var isFullScreen = false
    /// Toggles full screen on the player's window.
    var toggleFullScreen: () -> Void = { NSApp.keyWindow?.toggleFullScreen(nil) }

    var body: some View {
        HStack(spacing: 12) {
            Button("Back 10 seconds", systemImage: "gobackward.10") { model.skip(by: -Self.skip) }
                .keyboardShortcut(plainKey(.leftArrow))
            Button(
                model.isPlaying ? "Pause" : "Play",
                systemImage: model.isPlaying ? "pause.fill" : "play.fill",
                action: model.togglePlaying
            )
            .keyboardShortcut(plainKey(.space))
            .frame(width: 24)
            .disabled(model.isQuestionOpen)
            Button("Forward 10 seconds", systemImage: "goforward.10") { model.skip(by: Self.skip) }
                .keyboardShortcut(plainKey(.rightArrow))

            Text(clockText(dragPosition ?? model.currentTime))
                .monospacedDigit()
            seekBar
            Text(clockText(model.duration))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            if let start = model.skipToStartTime {
                Button("Skip to start (\(clockText(start)))", systemImage: "forward.end") { model.seek(to: start) }
                    .labelStyle(.titleAndIcon)
            }

            Menu(speedText(model.speed)) {
                ForEach(PlayerModel.speeds, id: \.self) { speed in
                    Button(speedText(speed)) { model.setSpeed(speed) }
                }
            }
            .fixedSize()
            .background(hiddenKeys)

            Button("Volume", systemImage: volumeIcon) { showsVolume.toggle() }
                .popover(isPresented: $showsVolume) { volumeControl }
                .help("Volume (M mutes)")

            Toggle("Captions", systemImage: "captions.bubble", isOn: Bindable(model).captionStyle.isOn)
                .toggleStyle(.button)
                .keyboardShortcut(plainKey("c"))
                .disabled(model.transcript.isEmpty)
                .help("Show captions (C)")
            captionMenu

            // `⇧F` is handled by `FullScreenWindow`, because SwiftUI `.keyboardShortcut` with `.shift` on `"f"` steals plain `F` on macOS.
            Toggle("Focus", systemImage: "viewfinder", isOn: focusBinding)
                .toggleStyle(.button)
                .disabled(!model.canFocus)
                .help("Show only the big panel (⇧F). Leaving focus restores the layout.")

            Toggle("Transcript", systemImage: "sidebar.right", isOn: Bindable(model).showsTranscript)
                .toggleStyle(.button)
                .keyboardShortcut(plainKey("t"))
                .disabled(model.isFocused)
                .help("Show the transcript (T)")
            Button("Mini Player", systemImage: "pip") { MiniPlayerWindow.shared.toggle(for: model) }
                .keyboardShortcut(plainKey("p"))
                .help("Open a small floating player (P)")
            quizToggle
            // `F` and `⌃⌘F` are handled by `FullScreenWindow`, so they keep working across full-screen transitions and control fading.
            Button(
                isFullScreen ? "Exit Full Screen" : "Full Screen",
                systemImage: isFullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                action: toggleFullScreen
            )
                .help(isFullScreen ? "Exit full screen (F)" : "Full screen (F)")
            // Hidden: only its shortcut is needed, to open the transcript with the cursor in its search field.
            Button("Search Transcript", action: model.requestSearch)
                .keyboardShortcut("f", modifiers: .command)
                .frame(width: 0, height: 0)
                .opacity(0)
                .accessibilityHidden(true)

            ForEach(Array(PanelKind.allCases.enumerated()), id: \.element) { number, panel in
                Toggle(panel.title, isOn: visibility(of: panel))
                    .toggleStyle(.button)
                    .keyboardShortcut(plainKey(KeyEquivalent(Character(String(number + 1)))))
                    .disabled(model.isFocused || !model.availablePanels.contains(panel))
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var captionMenu: some View {
        let style = Bindable(model).captionStyle
        return Menu("Caption Style", systemImage: "textformat.size") {
            Picker("Size", selection: style.size) {
                ForEach(CaptionStyle.Size.allCases) { Text($0.title).tag($0) }
            }
            Picker("Font", selection: style.typeface) {
                ForEach(CaptionStyle.Typeface.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Bold", isOn: style.bold)
            Picker("Color", selection: style.textColor) {
                ForEach(CaptionStyle.TextColor.allCases) { Text($0.title).tag($0) }
            }
            Picker("Background", selection: style.background) {
                ForEach(CaptionStyle.Background.allCases) { Text($0.title).tag($0) }
            }
            Picker("Position", selection: style.position) {
                ForEach(CaptionStyle.Position.allCases) { Text($0.title).tag($0) }
            }
            Divider()
            Button("Reset to Default") {
                let isOn = model.captionStyle.isOn
                model.captionStyle = CaptionStyle()
                model.captionStyle.isOn = isOn
            }
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(model.transcript.isEmpty)
        .help("Caption size, font, color, and position")
    }

    /// A shortcut with no modifier keys, or none while the viewer is typing a search or an answer.
    private func plainKey(_ key: KeyEquivalent) -> KeyboardShortcut? {
        model.isTyping ? nil : KeyboardShortcut(key, modifiers: [])
    }

    /// Questions on or off (Q) once the quiz is attached; before that, a dimmed icon whose tooltip is the app's status, such as "Writing questions…".
    @ViewBuilder
    private var quizToggle: some View {
        if let quiz = model.quiz {
            Toggle("Questions", systemImage: "questionmark.bubble", isOn: Binding(
                get: { quiz.isOn },
                set: { _ in model.toggleQuiz() }
            ))
            .toggleStyle(.button)
            .keyboardShortcut(plainKey("q"))
            .help(quizHelp(isOn: quiz.isOn))
        } else if let status = model.quizStatus {
            Label(status, systemImage: "questionmark.bubble")
                .foregroundStyle(.tertiary)
                .help(status)
        }
    }

    private func quizHelp(isOn: Bool) -> String {
        let base = isOn
            ? "Questions are on: playback pauses at each orange question mark on the seek bar (Q)"
            : "Questions are off (Q)"
        guard let status = model.quizStatus else { return base }
        return "\(base). \(status)"
    }

    /// The speaker's popover: mute and a volume slider.
    private var volumeControl: some View {
        HStack(spacing: 10) {
            Button(model.isMuted ? "Unmute" : "Mute", systemImage: volumeIcon) { model.toggleMute() }
                .help("Mute (M)")
            Slider(value: volumeBinding, in: 0...1)
                .frame(width: 160)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(12)
    }

    /// The speaker icon for the sound's state, crossed out when muted or at zero.
    private var volumeIcon: String {
        model.isMuted || model.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill"
    }

    private var volumeBinding: Binding<Float> {
        Binding(get: { model.volume }, set: { model.setVolume($0) })
    }

    private var focusBinding: Binding<Bool> {
        Binding(get: { model.isFocused }, set: { _ in model.toggleFocus() })
    }

    /// Hidden: `<` slows the speed down a step and `>` speeds it up, clamped at the ends. Both keys are typed with Shift. `m` mutes.
    private var hiddenKeys: some View {
        Group {
            Button("Slower") { model.setSpeed(PlayerModel.speed(after: model.speed, steppingBy: -1)) }
                .keyboardShortcut(plainKey("<"))
            Button("Faster") { model.setSpeed(PlayerModel.speed(after: model.speed, steppingBy: 1)) }
                .keyboardShortcut(plainKey(">"))
            Button("Mute") { model.toggleMute() }
                .keyboardShortcut(plainKey("m"))
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }

    /// The seek bar's range ends here, at least 1 s so the range is never empty.
    private var seekBarEnd: Double { max(model.duration, 1) }

    private var seekBar: some View {
        Slider(
            value: Binding(
                get: { dragPosition ?? model.currentTime },
                set: { dragPosition = $0 }
            ),
            in: 0...seekBarEnd,
            onEditingChanged: { dragging in
                if !dragging, let dragPosition {
                    model.seek(to: dragPosition)
                    self.dragPosition = nil
                }
            }
        )
        .disabled(model.duration == 0)
        .overlay { quizMarkers }
        .help(quizMarkersHelp ?? "")
    }

    /// A mark on the track at each question while questions are on: a question mark for one still ahead, a small tick for one passed or revealed. Clicks go through to the slider.
    @ViewBuilder
    private var quizMarkers: some View {
        if let quiz = model.quiz, quiz.isOn, model.duration > 0 {
            GeometryReader { geometry in
                ForEach(quiz.quiz.checkpoints) { checkpoint in
                    if let x = seekBarX(of: checkpoint.time, end: seekBarEnd, width: geometry.size.width) {
                        QuizMarker(isFinished: quiz.finished.contains(checkpoint.id))
                            .position(x: x, y: geometry.size.height / 2)
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// The seek bar's tooltip while questions are on, such as "Questions at 8:22, 14:13 (answered), 18:19", or nil.
    private var quizMarkersHelp: String? {
        guard let quiz = model.quiz, quiz.isOn, !quiz.quiz.checkpoints.isEmpty else { return nil }
        let times = quiz.quiz.checkpoints.map { checkpoint in
            clockText(checkpoint.time) + (quiz.finished.contains(checkpoint.id) ? " (answered)" : "")
        }
        return "Questions at " + times.joined(separator: ", ")
    }

    private func visibility(of panel: PanelKind) -> Binding<Bool> {
        Binding(
            get: { model.availablePanels.contains(panel) && model.layout.visible.contains(panel) },
            set: { _ in model.layout.toggle(panel) }
        )
    }
}

/// One question's mark on the seek bar.
private struct QuizMarker: View {
    /// Whether the question was passed or revealed, so it won't pause again.
    let isFinished: Bool

    var body: some View {
        if isFinished {
            Capsule()
                .fill(.secondary)
                .frame(width: 2, height: 8)
        } else {
            Image(systemName: "questionmark.circle.fill")
                .font(.system(size: 11, weight: .bold))
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.white, Color.orange)
                .shadow(color: .black.opacity(0.25), radius: 0.5, y: 0.5)
        }
    }
}
