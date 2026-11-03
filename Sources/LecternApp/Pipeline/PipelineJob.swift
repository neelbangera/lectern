/// One unit of background work, as stored in the job queue by kind and key.
enum PipelineJob: Hashable, Sendable {
    /// Canvas courses and Leccap site pages for every followed course.
    case discover
    /// The product API for one recording: playback info and Leccap's captions.
    case resolve(recordingID: Int)
    /// The recording's audio, compressed for speech.
    case fetchAudio(recordingID: Int)
    /// The temporary transcript from Parakeet, cleaned up.
    case transcribe(recordingID: Int)
    /// The final transcript from Leccap's captions, cleaned up. It replaces the temporary one.
    case finalize(recordingID: Int)
    /// The product API again for recent recordings that are still waiting for Leccap's captions.
    case checkCaptions
    /// One course's Drive slide folder.
    case syncSlides(courseID: Int)
    /// Writes the library into the `lectern-library` checkout, commits, and pushes.
    case publish

    /// The job's kind in the queue. Jobs of one kind run one at a time.
    var kind: String {
        switch self {
        case .discover: "discover"
        case .resolve: "resolve"
        case .fetchAudio: "fetchAudio"
        case .transcribe: "transcribe"
        case .finalize: "finalize"
        case .checkCaptions: "checkCaptions"
        case .syncSlides: "syncSlides"
        case .publish: "publish"
        }
    }

    /// The job's key within its kind: a recording or course id, or `all`.
    var key: String {
        switch self {
        case .discover, .checkCaptions, .publish: "all"
        case .resolve(let id), .fetchAudio(let id), .transcribe(let id), .finalize(let id): String(id)
        case .syncSlides(let id): String(id)
        }
    }

    /// The job a queue row stands for, or nil for a kind or key this build doesn't know.
    init?(kind: String, key: String) {
        let id = Int(key)
        switch (kind, id) {
        case ("discover", _): self = .discover
        case ("checkCaptions", _): self = .checkCaptions
        case ("publish", _): self = .publish
        case ("resolve", let id?): self = .resolve(recordingID: id)
        case ("fetchAudio", let id?): self = .fetchAudio(recordingID: id)
        case ("transcribe", let id?): self = .transcribe(recordingID: id)
        case ("finalize", let id?): self = .finalize(recordingID: id)
        case ("syncSlides", let id?): self = .syncSlides(courseID: id)
        default: return nil
        }
    }

    /// Kinds that need a sign-in, so they wait while it has expired.
    static func kinds(needing service: SignInService) -> Set<String> {
        switch service {
        case .umich: ["discover", "resolve", "checkCaptions"]
        case .google: ["syncSlides"]
        }
    }
}
