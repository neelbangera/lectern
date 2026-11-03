#if DEBUG
import Foundation
import LecternCore
import LecternLeccap

/// The local test lecture from the ignored `media/dev/lecture.json`.
struct DevelopmentLecture {
    /// The window value that opens this lecture from the Dev menu.
    static let windowValue = 0
    /// Where the config lives. An absolute path, because `media/` is absent from worktrees.
    static var configFile: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Documents/lectern/media/dev/lecture.json")
    }

    let title: String
    let info: PlaybackInfo
    let transcript: [TranscriptSegment]

    /// Reads a config and the saved product response it names.
    static func load(from file: URL = configFile) throws -> DevelopmentLecture {
        struct Config: Decodable {
            let title: String
            let videoURL: URL
            let product: String
        }
        do {
            let config = try JSONDecoder().decode(Config.self, from: Data(contentsOf: file))
            var info = try parseProduct(Data(contentsOf: URL(fileURLWithPath: config.product)))
            info.mp4URL = config.videoURL
            let transcript = info.captions.map {
                TranscriptSegment(start: $0.start, end: $0.end, text: $0.text, source: .leccap)
            }
            return DevelopmentLecture(title: config.title, info: info, transcript: transcript)
        } catch {
            throw DevelopmentLectureError(file: file)
        }
    }
}

/// The test lecture couldn't be read. The underlying error is dropped because it could include the video URL.
struct DevelopmentLectureError: Error, CustomStringConvertible {
    let file: URL

    var description: String {
        "Couldn't read \(file.lastPathComponent) or the product response it names. If macOS asked, allow access to the Documents folder."
    }
}
#endif
