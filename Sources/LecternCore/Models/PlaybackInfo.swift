import Foundation

/// Playback data for one recording from Leccap's product API, cached locally.
public struct PlaybackInfo: Codable, Sendable, Hashable {
    /// MP4 with video and slides.
    public var mp4URL: URL
    /// Pixel size of the MP4 frame.
    public var frameSize: Size
    /// Where the video sits in the frame, when it is not the whole frame.
    public var videoRect: Rect?
    /// Where the slides sit in the frame.
    public var slidesRect: Rect?
    /// Slide-change times, in the order Leccap gives them.
    public var slideTimes: [SlideTime]
    /// Whiteboard images, in order, with the time each appears.
    public var whiteboard: [WhiteboardImage]
    /// Folder that the whiteboard file names are relative to, or nil without a whiteboard.
    public var whiteboardFolder: URL?
    /// Whether Leccap shows the whiteboard by default.
    public var showWhiteboard: Bool
    /// Leccap's own captions, in order.
    public var captions: [Caption]

    /// Creates playback info.
    public init(
        mp4URL: URL,
        frameSize: Size,
        videoRect: Rect? = nil,
        slidesRect: Rect? = nil,
        slideTimes: [SlideTime] = [],
        whiteboard: [WhiteboardImage] = [],
        whiteboardFolder: URL? = nil,
        showWhiteboard: Bool = false,
        captions: [Caption] = []
    ) {
        self.mp4URL = mp4URL
        self.frameSize = frameSize
        self.videoRect = videoRect
        self.slidesRect = slidesRect
        self.slideTimes = slideTimes
        self.whiteboard = whiteboard
        self.whiteboardFolder = whiteboardFolder
        self.showWhiteboard = showWhiteboard
        self.captions = captions
    }
}

extension PlaybackInfo {
    /// Reads playback info. A cache written before `showWhiteboard` existed reads it as true, as it showed then.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            mp4URL: try container.decode(URL.self, forKey: .mp4URL),
            frameSize: try container.decode(Size.self, forKey: .frameSize),
            videoRect: try container.decodeIfPresent(Rect.self, forKey: .videoRect),
            slidesRect: try container.decodeIfPresent(Rect.self, forKey: .slidesRect),
            slideTimes: try container.decode([SlideTime].self, forKey: .slideTimes),
            whiteboard: try container.decode([WhiteboardImage].self, forKey: .whiteboard),
            whiteboardFolder: try container.decodeIfPresent(URL.self, forKey: .whiteboardFolder),
            showWhiteboard: try container.decodeIfPresent(Bool.self, forKey: .showWhiteboard) ?? true,
            captions: try container.decode([Caption].self, forKey: .captions)
        )
    }
}

/// A slide-change marker: the slide number and when it appears.
public struct SlideTime: Codable, Sendable, Hashable {
    /// Slide number as Leccap numbers it.
    public var number: Int
    /// Seconds into the recording.
    public var seconds: Double

    /// Creates a slide-change marker.
    public init(number: Int, seconds: Double) {
        self.number = number
        self.seconds = seconds
    }
}

/// A whiteboard image and the time it appears.
public struct WhiteboardImage: Codable, Sendable, Hashable {
    /// File name in the whiteboard folder, such as `a1-0.jpg`.
    public var file: String
    /// Seconds into the recording.
    public var seconds: Double

    /// Creates a whiteboard entry.
    public init(file: String, seconds: Double) {
        self.file = file
        self.seconds = seconds
    }
}

/// One Leccap caption cue.
public struct Caption: Codable, Sendable, Hashable {
    /// Seconds into the recording where the cue starts.
    public var start: Double
    /// Seconds where the cue ends.
    public var end: Double
    /// Caption text.
    public var text: String

    /// Creates a caption cue.
    public init(start: Double, end: Double, text: String) {
        self.start = start
        self.end = end
        self.text = text
    }
}
