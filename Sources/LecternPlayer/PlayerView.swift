import SwiftUI

/// The player: resizable camera, slides, and whiteboard panels beside the transcript, with controls below.
public struct PlayerView: View {
    private static let space = "player"

    @Bindable private var model: PlayerModel
    /// Whether the `?` key help overlay is up.
    @State private var showsKeyHelp = false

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
            Divider()
            PlayerControls(model: model)
        }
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
        .focusedSceneValue(\.playbackTarget, PlaybackTarget(model: model, showsKeyHelp: $showsKeyHelp))
        .navigationTitle(model.title)
        .onDisappear {
            model.stop()
            MiniPlayerWindow.shared.close(for: model)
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
                CaptionView(text: caption, width: frame.width, style: model.captionStyle)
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
