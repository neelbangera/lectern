import Foundation
import LecternCore

/// Parses `GET /leccap/player/api/product/?rk=<rk>` into the playback data for one recording.
public func parseProduct(_ data: Data) throws -> PlaybackInfo {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let response = try decoder.decode(ProductResponse.self, from: data)
    guard let product = response.info.products.first else {
        throw LeccapParseError.missingProduct
    }

    let mediaBase = "https:" + response.mediaPrefix + response.sitekey + "/"
    guard let mp4URL = URL(string: mediaBase + product.movieExportedName + ".mp4") else {
        throw LeccapParseError.malformed("MP4 URL")
    }

    let whiteboardSource = response.info.auxSources?.first { $0.kind == "writing-surface" }
    let whiteboard = (whiteboardSource?.images ?? []).map {
        WhiteboardImage(file: $0.head, seconds: $0.seconds)
    }
    var whiteboardFolder: URL?
    if !whiteboard.isEmpty {
        guard let folder = whiteboardSource?.folder,
              let url = URL(string: mediaBase + folder + "/")
        else {
            throw LeccapParseError.malformed("whiteboard folder")
        }
        whiteboardFolder = url
    }

    return PlaybackInfo(
        mp4URL: mp4URL,
        frameSize: Size(width: product.movieExportedWidth, height: product.movieExportedHeight),
        videoRect: try layoutRect(
            present: product.movieExportedVideoPresent,
            left: product.movieExportedVideoLeft,
            top: product.movieExportedVideoTop,
            width: product.movieExportedVideoWidth,
            height: product.movieExportedVideoHeight
        ),
        slidesRect: try layoutRect(
            present: product.movieExportedSlidesPresent,
            left: product.movieExportedSlidesLeft,
            top: product.movieExportedSlidesTop,
            width: product.movieExportedSlidesWidth,
            height: product.movieExportedSlidesHeight
        ),
        slideTimes: (response.info.thumbnails ?? []).map {
            SlideTime(number: $0.head, seconds: $0.seconds)
        },
        whiteboard: whiteboard,
        whiteboardFolder: whiteboardFolder,
        captions: (response.info.captions ?? []).map {
            Caption(start: $0.intime, end: $0.outtime, text: $0.text)
        }
    )
}

/// A layout rectangle, present only when Leccap sets its `_present` flag to 1.
private func layoutRect(
    present: Int?, left: Double?, top: Double?, width: Double?, height: Double?
) throws -> Rect? {
    guard present == 1 else { return nil }
    guard let left, let top, let width, let height else {
        throw LeccapParseError.malformed("layout rectangle")
    }
    return Rect(x: left, y: top, w: width, h: height)
}

/// The product response, with only the fields the parser reads.
private struct ProductResponse: Decodable {
    let sitekey: String
    let mediaPrefix: String
    let info: Info

    /// The `info` object.
    struct Info: Decodable {
        let products: [Product]
        let thumbnails: [TimedPair<Int>]?
        let auxSources: [AuxSource]?
        let captions: [CaptionCue]?
    }

    /// One entry in `info.products`: the MP4 and where each view sits in it.
    struct Product: Decodable {
        let movieExportedName: String
        let movieExportedWidth: Double
        let movieExportedHeight: Double
        let movieExportedVideoPresent: Int?
        let movieExportedVideoLeft: Double?
        let movieExportedVideoTop: Double?
        let movieExportedVideoWidth: Double?
        let movieExportedVideoHeight: Double?
        let movieExportedSlidesPresent: Int?
        let movieExportedSlidesLeft: Double?
        let movieExportedSlidesTop: Double?
        let movieExportedSlidesWidth: Double?
        let movieExportedSlidesHeight: Double?
    }

    /// An extra view that is not in the MP4, such as the whiteboard image sequence.
    struct AuxSource: Decodable {
        let kind: String
        let folder: String?
        let images: [TimedPair<String>]?
    }

    /// One caption cue from `info.captions`.
    struct CaptionCue: Decodable {
        let text: String
        let intime: Double
        let outtime: Double
    }
}

/// Leccap's `[value, seconds]` pair, such as a slide number with its time.
private struct TimedPair<Head: Decodable>: Decodable {
    let head: Head
    let seconds: Double

    init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        head = try container.decode(Head.self)
        seconds = try container.decode(Double.self)
    }
}
