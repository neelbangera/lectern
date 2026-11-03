import AVFoundation
import AppKit
import LecternCore
import SwiftUI

/// One panel's crop of the shared player's video, kept at the crop's aspect ratio.
struct CroppedVideoView: NSViewRepresentable {
    let player: AVPlayer
    let region: PanelRegion
    let onFirstFrame: @MainActor @Sendable () -> Void

    func makeNSView(context: Context) -> CroppedVideoNSView {
        CroppedVideoNSView(player: player, onFirstFrame: onFirstFrame)
    }

    func updateNSView(_ view: CroppedVideoNSView, context: Context) {
        view.region = region
    }
}

/// Shows part of a video by placing a full-frame `AVPlayerLayer` inside a smaller clipping layer.
final class CroppedVideoNSView: NSView {
    var region: PanelRegion? {
        didSet {
            if region != oldValue { needsLayout = true }
        }
    }

    private let clip = CALayer()
    private let video: AVPlayerLayer
    private var frameObservation: NSKeyValueObservation?

    init(player: AVPlayer, onFirstFrame: @escaping @MainActor @Sendable () -> Void) {
        video = AVPlayerLayer(player: player)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        clip.masksToBounds = true
        video.videoGravity = .resize
        clip.addSublayer(video)
        layer?.addSublayer(clip)
        frameObservation = video.observe(\.isReadyForDisplay, options: [.initial]) { layer, _ in
            guard layer.isReadyForDisplay else { return }
            Task { @MainActor in onFirstFrame() }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Not used from a nib")
    }

    /// Clicks go to the SwiftUI panel on top.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        guard let region else { return }
        let placed = Self.placement(of: region, in: bounds.size)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clip.frame = placed.clip
        video.frame = placed.video
        CATransaction.commit()
    }

    /// Where the clip goes in the panel, and the full video frame inside the clip. Both use layer coordinates, with the origin at the bottom left.
    nonisolated static func placement(of region: PanelRegion, in size: CGSize) -> (clip: CGRect, video: CGRect) {
        let width = min(size.width, size.height * region.aspect)
        let height = width / region.aspect
        let clip = CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)

        let crop = region.normalized
        let fullWidth = width / crop.w
        let fullHeight = height / crop.h
        let bottomGap = 1 - crop.y - crop.h
        let video = CGRect(x: -crop.x * fullWidth, y: -bottomGap * fullHeight, width: fullWidth, height: fullHeight)
        return (clip, video)
    }
}
