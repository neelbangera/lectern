import AppKit
import SwiftUI

/// The player: resizable camera, slides, and whiteboard panels beside the transcript, with controls below. In full screen the controls float over the bottom, fading out while the lecture plays and the pointer rests.
public struct PlayerView: View {
    private static let space = "player"
    /// How long the pointer rests in full screen before the controls fade.
    private static let controlsDelay = Duration.seconds(2.5)

    @Bindable private var model: PlayerModel
    /// Whether the `?` key help overlay is up.
    @State private var showsKeyHelp = false
    /// Whether the window is in full screen.
    @State private var isFullScreen = false
    /// Keeps a reference to the player's window for full screen toggles.
    @State private var fullScreen = FullScreenController()
    /// Whether the full-screen controls are showing.
    @State private var showsControls = true
    /// Whether the pointer is over the full-screen controls, which keeps them up.
    @State private var isOverControls = false
    /// Fades the full-screen controls once the pointer rests.
    @State private var hidingControls: Task<Void, Never>?
    /// The height of the full-screen controls, which bottom captions stay above while they show.
    @State private var controlsHeight: CGFloat = 0

    /// Creates the view for a lecture.
    public init(model: PlayerModel) {
        self.model = model
    }

    public var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geometry in
                arrangement(in: geometry.size)
            }
            .overlay(alignment: .topTrailing) {
                // The speed, for a second after a change, then it fades.
                if let note = model.speedNote {
                    Text(note)
                        .font(.title2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                        .padding(16)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: model.speedNote)
            .overlay {
                // The open question, over the video with the video dimmed behind it.
                if let quiz = model.quiz, let checkpoint = quiz.active {
                    QuizCard(model: model, session: quiz, checkpoint: checkpoint)
                        .id(checkpoint.id)
                }
            }
            if !isFullScreen {
                Divider()
                PlayerControls(model: model, toggleFullScreen: fullScreen.toggleFullScreen)
            }
        }
        .overlay(alignment: .bottom) {
            if isFullScreen {
                PlayerControls(model: model, isFullScreen: true, toggleFullScreen: fullScreen.toggleFullScreen)
                    .background(.regularMaterial)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { controlsHeight = $0 }
                    .onHover { over in
                        isOverControls = over
                        revealControls()
                    }
                    .opacity(showsControls ? 1 : 0)
                    .allowsHitTesting(showsControls)
            }
        }
        .onContinuousHover { phase in
            if case .active = phase { revealControls() }
        }
        .onChange(of: isFullScreen) { revealControls() }
        .onChange(of: model.isPlaying) { revealControls() }
        .background(
            FullScreenWindow(
                isFullScreen: $isFullScreen,
                controller: fullScreen,
                isTyping: { model.isTyping },
                toggleFocus: {
                    if model.canFocus { model.toggleFocus() }
                }
            )
        )
        .overlay {
            if let failure = model.failure {
                ContentUnavailableView("Can't play this lecture", systemImage: "exclamationmark.triangle", description: Text(failure))
                    .background(.background)
            }
        }
        .overlay {
            if showsKeyHelp {
                KeyHelpOverlay { showsKeyHelp = false }
            }
        }
        .background(keyHelpKey)
        .focusedSceneValue(
            \.playbackTarget,
            PlaybackTarget(model: model, showsKeyHelp: $showsKeyHelp, toggleFullScreen: fullScreen.toggleFullScreen)
        )
        .navigationTitle(model.title)
        .onDisappear {
            model.stop()
            MiniPlayerWindow.shared.close(for: model)
        }
    }

    /// Shows the full-screen controls, then fades them and the pointer after it rests, unless the lecture is paused or the pointer is over them.
    private func revealControls() {
        if !showsControls {
            withAnimation(.easeOut(duration: 0.2)) { showsControls = true }
        }
        hidingControls?.cancel()
        guard isFullScreen, model.isPlaying, !isOverControls else { return }
        hidingControls = Task {
            try? await Task.sleep(for: Self.controlsDelay)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.4)) { showsControls = false }
            NSCursor.setHiddenUntilMouseMoves(true)
        }
    }

    /// Hidden: `?` (typed with Shift) shows or hides the key help, unless the viewer is typing a search.
    private var keyHelpKey: some View {
        Button("Keyboard Shortcuts") { showsKeyHelp.toggle() }
            .keyboardShortcut(model.isTyping ? nil : KeyboardShortcut("?", modifiers: []))
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
    }

    private func arrangement(in size: CGSize) -> some View {
        let frames = model.frames(in: size)
        // Everything keeps its place in this ZStack, so a swap moves panels without rebuilding their video layers.
        return ZStack(alignment: .topLeading) {
            ForEach(PanelKind.allCases) { kind in
                if let frame = frames.panels[kind] {
                    PlayerPanel(kind: kind, model: model)
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                }
            }
            if let lead = frames.lead, let frame = frames.panels[lead], let caption = model.caption {
                // In full screen, a bottom caption rises above the controls while they cover the panel.
                let covered = isFullScreen && showsControls ? max(0, frame.maxY - (size.height - controlsHeight)) : 0
                CaptionView(text: caption, width: frame.width, style: model.captionStyle)
                    .padding(.bottom, model.captionStyle.position == .top ? 0 : covered)
                    .animation(.easeOut(duration: 0.2), value: covered)
                    .frame(width: frame.width, height: frame.height, alignment: model.captionStyle.position == .top ? .top : .bottom)
                    .position(x: frame.midX, y: frame.midY)
                    .allowsHitTesting(false)
            }
            if let transcript = frames.transcript {
                TranscriptPanel(model: model)
                    .frame(width: transcript.width, height: transcript.height)
                    .position(x: transcript.midX, y: transcript.midY)
            }
            dividers(frames, size: size)
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(.named(Self.space))
    }

    @ViewBuilder
    private func dividers(_ frames: PlayerFrames, size: CGSize) -> some View {
        if let frame = frames.transcriptDivider {
            PanelDivider(frame: frame, axis: .horizontal, space: Self.space) { point in
                model.layout.dragTranscriptDivider(toX: point.x, width: size.width)
            }
        }
        if let frame = frames.bigDivider {
            let stageWidth = frames.transcriptDivider?.minX ?? size.width
            PanelDivider(frame: frame, axis: .horizontal, space: Self.space) { point in
                model.layout.dragBigDivider(toX: point.x, stageWidth: stageWidth)
            }
        }
        if let frame = frames.sideDivider {
            PanelDivider(frame: frame, axis: .vertical, space: Self.space) { point in
                model.layout.dragSideDivider(toY: point.y, height: size.height)
            }
        }
    }
}

/// Which F-key shortcut a key-down event asks for, or nil for anything else.
/// Handled at the window instead of with SwiftUI `.keyboardShortcut`, because SwiftUI lowercases `"F"` on macOS and AppKit ignores `.shift` on lowercase key equivalents, so a `⇧F` shortcut steals plain `F` and never answers `⇧F`.
enum PlayerFKeyAction: Equatable {
    /// Plain `F`: full screen while not typing.
    case fullScreen
    /// `⌃⌘F`: standard Mac full screen, even while typing.
    case systemFullScreen
    /// `⇧F`: focus mode while not typing.
    case focus

    static func match(charactersIgnoringModifiers: String?, modifierFlags: NSEvent.ModifierFlags) -> Self? {
        guard charactersIgnoringModifiers?.lowercased() == "f" else { return nil }
        let modifiers = modifierFlags.intersection([.command, .control, .option, .shift])
        switch modifiers {
        case []:
            return .fullScreen
        case .shift:
            return .focus
        case [.control, .command]:
            return .systemFullScreen
        default:
            return nil
        }
    }
}

/// Holds the player's window so the controls, Playback menu, and `F` / `⌃⌘F` keys all toggle full screen on it.
@MainActor
final class FullScreenController {
    weak var window: NSWindow?

    func toggleFullScreen() {
        guard let target = window ?? NSApp.keyWindow else { return }
        Self.enableFullScreen(on: target)
        target.toggleFullScreen(nil)
    }

    static func enableFullScreen(on window: NSWindow) {
        // `windowFullScreenBehavior(.enabled)` doesn't reach a `Window` scene's window, which then only zooms and ignores `toggleFullScreen`.
        window.collectionBehavior.remove([.fullScreenNone, .fullScreenAuxiliary])
        window.collectionBehavior.insert(.fullScreenPrimary)
    }
}

/// Lets the window holding this view go full screen, reports whether it is, and handles `F`, `⇧F`, and `⌃⌘F` reliably across layout changes and control fading.
struct FullScreenWindow: NSViewRepresentable {
    @Binding var isFullScreen: Bool
    let controller: FullScreenController
    let isTyping: () -> Bool
    let toggleFocus: () -> Void

    func makeNSView(context: Context) -> Hook { Hook() }

    func updateNSView(_ hook: Hook, context: Context) {
        hook.changed = { isFullScreen = $0 }
        hook.controller = controller
        hook.isTyping = isTyping
        hook.toggleFocus = toggleFocus
        if let window = hook.window {
            controller.window = window
            FullScreenController.enableFullScreen(on: window)
        }
    }

    static func dismantleNSView(_ hook: Hook, coordinator: ()) {
        hook.teardown()
    }

    final class Hook: NSView {
        var changed: (Bool) -> Void = { _ in }
        var controller: FullScreenController?
        var isTyping: () -> Bool = { false }
        var toggleFocus: () -> Void = {}
        private weak var observedWindow: NSWindow?
        nonisolated(unsafe) private var keyMonitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopMonitoring()
            NotificationCenter.default.removeObserver(self)
            guard let window else {
                if controller?.window === observedWindow {
                    controller?.window = nil
                }
                observedWindow = nil
                return
            }
            observedWindow = window
            controller?.window = window
            FullScreenController.enableFullScreen(on: window)
            for name in [NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(report), name: name, object: window)
            }
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.handleKeyDown(event) ?? event
            }
            // Later, because this can run while SwiftUI updates the view.
            Task { self.report() }
        }

        func teardown() {
            stopMonitoring()
            NotificationCenter.default.removeObserver(self)
            if controller?.window === observedWindow {
                controller?.window = nil
            }
            observedWindow = nil
        }

        func handleKeyDown(_ event: NSEvent) -> NSEvent? {
            guard let window,
                  window.isKeyWindow,
                  window.attachedSheet == nil,
                  NSApp.modalWindow == nil,
                  event.window === window
            else { return event }
            guard let action = PlayerFKeyAction.match(
                charactersIgnoringModifiers: event.charactersIgnoringModifiers,
                modifierFlags: event.modifierFlags
            ) else { return event }

            switch action {
            case .fullScreen:
                guard !isTyping(), !Self.isEditingText(in: window) else { return event }
                if !event.isARepeat {
                    controller?.toggleFullScreen()
                }
                return nil
            case .systemFullScreen:
                if !event.isARepeat {
                    controller?.toggleFullScreen()
                }
                return nil
            case .focus:
                guard !isTyping(), !Self.isEditingText(in: window) else { return event }
                if !event.isARepeat {
                    toggleFocus()
                }
                return nil
            }
        }

        private static func isEditingText(in window: NSWindow) -> Bool {
            guard let textView = window.firstResponder as? NSTextView else { return false }
            return textView.isEditable
        }

        private func stopMonitoring() {
            if let keyMonitor {
                NSEvent.removeMonitor(keyMonitor)
                self.keyMonitor = nil
            }
        }

        deinit {
            if let keyMonitor {
                NSEvent.removeMonitor(keyMonitor)
            }
        }

        @objc private func report() {
            changed(window?.styleMask.contains(.fullScreen) ?? false)
        }
    }
}

/// The current caption, centered near the top or bottom of the big panel in the viewer's style. The text grows with the panel, within limits.
private struct CaptionView: View {
    let text: String
    let width: CGFloat
    let style: CaptionStyle

    var body: some View {
        let outline = style.background == .none ? Color.black : .clear
        Text(text)
            .font(.system(size: style.pointSize(forWidth: width), weight: style.bold ? .bold : .medium, design: style.typeface.design))
            .foregroundStyle(style.textColor.color)
            .shadow(color: outline, radius: 1)
            .shadow(color: outline, radius: 2)
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.black.opacity(style.background.opacity), in: RoundedRectangle(cornerRadius: 6))
            .frame(maxWidth: width * 0.85)
            .padding(style.position == .top ? .top : .bottom, 16)
    }
}

/// A draggable gap between panels. `axis` is the direction it moves.
private struct PanelDivider: View {
    /// How far past the visible gap a drag can start, on each side.
    private static let reach: CGFloat = 3

    let frame: CGRect
    let axis: Axis
    let space: String
    let moved: (CGPoint) -> Void

    var body: some View {
        let target = axis == .horizontal
            ? frame.insetBy(dx: -Self.reach, dy: 0)
            : frame.insetBy(dx: 0, dy: -Self.reach)
        Color.clear
            .contentShape(Rectangle())
            .frame(width: target.width, height: target.height)
            .pointerStyle(axis == .horizontal ? .columnResize : .rowResize)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named(space))
                    .onChanged { moved($0.location) }
            )
            .position(x: target.midX, y: target.midY)
    }
}

/// One panel: its picture, a label, and a way to make it big.
private struct PlayerPanel: View {
    let kind: PanelKind
    let model: PlayerModel
    @State private var isHovering = false

    var body: some View {
        content
            .overlay {
                if kind != .whiteboard, !model.hasFrame || model.isBuffering {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .overlay {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { model.layout.big = kind }
            }
            .overlay(alignment: .topLeading) {
                if isHovering {
                    chrome
                }
            }
            .onHover { isHovering = $0 }
    }

    @ViewBuilder
    private var content: some View {
        switch kind {
        case .camera:
            video(model.regions.camera)
        case .slides:
            video(model.regions.slides)
        case .whiteboard:
            WhiteboardPanel(store: model.whiteboard)
        }
    }

    @ViewBuilder
    private func video(_ region: PanelRegion?) -> some View {
        if let region {
            CroppedVideoView(player: model.player, region: region, onFirstFrame: model.frameShown)
        }
    }

    private var chrome: some View {
        HStack(spacing: 6) {
            Text(kind.title)
            if model.layout.big != kind {
                Button("Make Big", systemImage: "arrow.up.left.and.arrow.down.right") { model.layout.big = kind }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Make this panel big")
            }
        }
        .font(.caption)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 5))
        .padding(6)
    }
}

/// The `?` overlay: every key from `KeyHelp.entries`, then the transcript's and the library's keys under their own headings. A click on the dimmed area or Esc closes it.
private struct KeyHelpOverlay: View {
    let close: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.5)
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
            VStack(alignment: .leading, spacing: 14) {
                Text("Keyboard Shortcuts")
                    .font(.title2.weight(.semibold))
                Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 8) {
                    ForEach(KeyHelp.entries) { entry in
                        row(keys: entry.keys, title: entry.title)
                    }
                    heading("In the Transcript")
                    ForEach(KeyHelp.transcriptEntries) { row(keys: $0.keys, title: $0.title) }
                    heading("In the Library")
                    ForEach(KeyHelp.libraryEntries) { row(keys: $0.keys, title: $0.title) }
                }
                Text("Press Esc to close.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
        .background {
            // Hidden: Esc closes the overlay.
            Button("Close Key Help", action: close)
                .keyboardShortcut(.escape, modifiers: [])
                .frame(width: 0, height: 0)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }
    private func row(keys: String, title: String) -> some View {
        GridRow {
            Text(keys)
                .font(.body.monospaced().weight(.semibold))
                .gridColumnAlignment(.trailing)
            Text(title)
        }
    }

    private func heading(_ title: String) -> some View {
        GridRow {
            Text(title)
                .font(.headline)
                .padding(.top, 6)
                .gridCellColumns(2)
        }
    }
}

/// The whiteboard image at the current time.
private struct WhiteboardPanel: View {
    let store: WhiteboardStore

    var body: some View {
        ZStack {
            Color.black
            if let image = store.image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
            } else if store.failed {
                Text("The whiteboard image couldn't load.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
                    .controlSize(.small)
            }
        }
    }
}
