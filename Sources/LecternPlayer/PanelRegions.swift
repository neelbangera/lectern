import LecternCore

/// A panel's crop of the video frame.
struct PanelRegion: Equatable {
    /// The crop as fractions of the frame, with the origin at the top left.
    var normalized: Rect
    /// Width over height of the crop in pixels.
    var aspect: Double
}

/// Where the camera and slides sit in the composite video, from Leccap's product data.
struct PanelRegions: Equatable {
    var camera: PanelRegion?
    var slides: PanelRegion?

    /// Builds the regions. A recording with no layout at all shows its whole frame as the camera.
    init(_ info: PlaybackInfo) {
        let wholeFrame = Rect(x: 0, y: 0, w: info.frameSize.width, h: info.frameSize.height)
        let cameraRect = info.videoRect ?? (info.slidesRect == nil ? wholeFrame : nil)
        camera = cameraRect.flatMap { Self.region($0, in: info.frameSize) }
        slides = info.slidesRect.flatMap { Self.region($0, in: info.frameSize) }
    }

    private static func region(_ rect: Rect, in frame: Size) -> PanelRegion? {
        guard rect.h > 0, let normalized = rect.normalized(in: frame) else { return nil }
        return PanelRegion(normalized: normalized, aspect: rect.w / rect.h)
    }
}
