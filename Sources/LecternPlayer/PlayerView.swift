import SwiftUI

/// The player: resizable camera, slides, and whiteboard panels beside the transcript, with controls below.
public struct PlayerView: View {
    private static let space = "player"

    @Bindable private var model: PlayerModel

    /// Creates the view for a lecture.
    public init(model: PlayerModel) {
        self.model = model
    }

    public var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geometry in
                arrangement(in: geometry.size)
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
        .navigationTitle(model.title)
        .onDisappear(perform: model.stop)
    }

    private func arrangement(in size: CGSize) -> some View {
        let frames = model.layout.frames(in: size, available: model.availablePanels)
        // Everything keeps its place in this ZStack, so a swap moves panels without rebuilding their video layers.
        return ZStack(alignment: .topLeading) {
            ForEach(PanelKind.allCases) { kind in
                if let frame = frames.panels[kind] {
                    PlayerPanel(kind: kind, model: model)
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                }
            }
            TranscriptPanel(model: model)
                .frame(width: frames.transcript.width, height: frames.transcript.height)
                .position(x: frames.transcript.midX, y: frames.transcript.midY)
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
        if let frame = frames.bigDivider, let stage = frames.transcriptDivider {
            PanelDivider(frame: frame, axis: .horizontal, space: Self.space) { point in
                model.layout.dragBigDivider(toX: point.x, stageWidth: stage.minX)
            }
        }
        if let frame = frames.sideDivider {
            PanelDivider(frame: frame, axis: .vertical, space: Self.space) { point in
                model.layout.dragSideDivider(toY: point.y, height: size.height)
            }
        }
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
