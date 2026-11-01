/// A rectangle in pixels, with the origin at the top left.
public struct Rect: Codable, Sendable, Hashable {
    /// Left edge.
    public var x: Double
    /// Top edge.
    public var y: Double
    /// Width.
    public var w: Double
    /// Height.
    public var h: Double

    /// Creates a rectangle.
    public init(x: Double, y: Double, w: Double, h: Double) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    /// This rectangle as fractions of a frame of the given size, or nil if the frame is empty.
    public func normalized(in frame: Size) -> Rect? {
        guard frame.width > 0, frame.height > 0 else { return nil }
        return Rect(
            x: x / frame.width,
            y: y / frame.height,
            w: w / frame.width,
            h: h / frame.height
        )
    }
}

/// A width and height in pixels.
public struct Size: Codable, Sendable, Hashable {
    /// Width.
    public var width: Double
    /// Height.
    public var height: Double

    /// Creates a size.
    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}
