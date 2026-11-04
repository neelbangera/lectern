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

    guard let frameWidth = product.movieExportedWidth.value,
          let frameHeight = product.movieExportedHeight.value
    else {
        throw LeccapParseError.malformed("frame size")
    }

    return PlaybackInfo(
        mp4URL: mp4URL,
        frameSize: Size(width: frameWidth, height: frameHeight),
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
        showWhiteboard: response.info.showWhiteboard ?? false,
        captions: (response.info.captions ?? []).map {
            Caption(start: $0.intime, end: $0.outtime, text: captionText($0.text))
        }
    )
}

/// Caption text with Leccap's line-break tags turned into spaces.
private func captionText(_ text: String) -> String {
    text.replacing(/\s*<br\s*\/?>\s*/.ignoresCase(), with: " ")
}

/// A layout rectangle, present only when Leccap sets its `_present` flag to 1.
private func layoutRect(
    present: LooseNumber?, left: LooseNumber?, top: LooseNumber?, width: LooseNumber?, height: LooseNumber?
) throws -> Rect? {
    guard present?.value == 1 else { return nil }
    guard let left = left?.value, let top = top?.value,
          let width = width?.value, let height = height?.value
    else {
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
        let showWhiteboard: Bool?
    }

    /// One entry in `info.products`: the MP4 and where each view sits in it.
    struct Product: Decodable {
        let movieExportedName: String
        let movieExportedWidth: LooseNumber
        let movieExportedHeight: LooseNumber
        let movieExportedVideoPresent: LooseNumber?
        let movieExportedVideoLeft: LooseNumber?
        let movieExportedVideoTop: LooseNumber?
        let movieExportedVideoWidth: LooseNumber?
        let movieExportedVideoHeight: LooseNumber?
        let movieExportedSlidesPresent: LooseNumber?
        let movieExportedSlidesLeft: LooseNumber?
        let movieExportedSlidesTop: LooseNumber?
        let movieExportedSlidesWidth: LooseNumber?
        let movieExportedSlidesHeight: LooseNumber?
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

/// A number Leccap may send as a JSON number or as a string; the real API sends strings for the `movie_exported_*` fields. Nil when the string isn't a number.
private struct LooseNumber: Decodable {
    let value: Double?

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Double.self) {
            value = number
        } else {
            value = Double(try container.decode(String.self))
        }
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
