import AVFoundation
import LecternCore
import Observation

/// One lecture's playback: a single `AVPlayer` that every video panel shows, the clock that drives the transcript and whiteboard, and the layout.
@MainActor
@Observable
public final class PlayerModel {
    /// The speeds the viewer can pick.
    public static let speeds: [Float] = [1, 1.25, 1.5, 1.75, 2]
    /// How often the clock updates, in seconds.
    private static let tick = 0.25

    /// Window title.
    public let title: String
    /// The transcript, in time order.
    public let transcript: [TranscriptSegment]
    /// "Temporary" or "Final" for the transcript, or nil when it has no label.
    let transcriptLabel: String?
    /// The one player. Exposed for development timing checks.
    public let player: AVPlayer
    /// Arrangement of the panels. A change is saved for the course when the model has a memory.
    public var layout = PlayerLayout() {
        didSet {
            clockChanged(currentTime)
            memory?.save(layout: layout)
        }
    }

    /// Playback position in seconds.
    public private(set) var currentTime = 0.0
    /// Recording length in seconds, or 0 until the video has loaded.
    public private(set) var duration = 0.0
    /// Whether the viewer has pressed play.
    public private(set) var isPlaying = false
    /// Whether playback is waiting on the network.
    public private(set) var isBuffering = false
    /// Whether a video frame has reached a panel.
    public private(set) var hasFrame = false
    /// Why the video can't play, or nil. Never holds the URL.
    public private(set) var failure: String?
    /// Index of the transcript segment at the current time.
    public private(set) var currentSegment: Int?
    /// The chosen playback speed.
    public private(set) var speed: Float = 1
    /// Whether the transcript sidebar is open. Closed by default; the choice is saved for every recording when the model has a memory.
    public var showsTranscript = false {
        didSet { memory?.save(showsTranscript: showsTranscript) }
    }
    /// Whether the transcript's search field has the cursor, so single-key shortcuts stay out of the way of typing.
    var isTypingSearch = false
    /// Bumped to open the transcript and put the cursor in its search field.
    private(set) var searchRequest = 0

    /// Whether and how captions show on the big panel. A change is saved for every recording when the model has a memory.
    public var captionStyle = CaptionStyle() {
        didSet { memory?.save(captionStyle: captionStyle) }
    }

    /// Opens the transcript and asks it to focus its search field.
    func requestSearch() {
        showsTranscript = true
        searchRequest += 1
    }

    /// The whole transcript as plain text, one `[4:05] words` line per segment, under the title.
    var transcriptText: String {
        let lines = transcript.map { "[\(clockText($0.start))] \($0.text)" }
        return ([title, ""] + lines).joined(separator: "\n") + "\n"
    }

    /// Indices of the segments whose text contains `query`, ignoring case and accents. Blank text matches nothing.
    func segments(matching query: String) -> [Int] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return [] }
        return transcript.indices.filter {
            transcript[$0].text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    /// The words spoken at the current time, for the captions. Nil when captions are off or nobody is speaking.
    var caption: String? {
        guard captionStyle.isOn, let currentSegment else { return nil }
        let segment = transcript[currentSegment]
        // A segment without an end runs until the next one starts.
        let next = transcript.indices.contains(currentSegment + 1) ? transcript[currentSegment + 1].start : nil
        guard let end = segment.end ?? next else { return segment.text }
        return currentTime < end ? segment.text : nil
    }

    let regions: PanelRegions
    let whiteboard: WhiteboardStore

    @ObservationIgnored private let segmentStarts: [Double]
    @ObservationIgnored private let whiteboardTimes: [Double]
    @ObservationIgnored private let memory: PlayerMemory?
    /// The saved position, until the video is ready and playback has moved there.
    @ObservationIgnored private var resumeAt: Double?
    @ObservationIgnored private var currentWhiteboard: Int?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    #if DEBUG
    @ObservationIgnored private var rateObserver: (any NSObjectProtocol)?
    #endif

    /// Creates a model and starts buffering the video, paused. A layout saved for the course, or a position saved for the recording, wins over the defaults.
    public init(
        title: String,
        info: PlaybackInfo,
        transcript: [TranscriptSegment],
        transcriptState: TranscriptState = .none,
        memory: PlayerMemory? = nil
    ) {
        self.title = title
        self.transcript = transcript
        transcriptLabel = switch transcriptState {
        case .temporary: "Temporary"
        case .final: "Final"
        case .none: nil
        }
        segmentStarts = transcript.map(\.start)
        whiteboardTimes = info.whiteboard.map(\.seconds)
        regions = PanelRegions(info)
        whiteboard = WhiteboardStore(images: info.whiteboard, folder: info.whiteboardFolder)
        self.memory = memory

        let item = AVPlayerItem(asset: AVURLAsset(url: info.mp4URL))
        // Keeps speech clear above 1×.
        item.audioTimePitchAlgorithm = .timeDomain
        player = AVPlayer(playerItem: item)
        observe(item)
        // Leccap hides the whiteboard by default; the viewer can still show it, and a saved layout keeps what the viewer chose.
        let saved = memory?.savedLayout()
        layout = saved ?? PlayerLayout()
        if saved == nil, !info.showWhiteboard {
            layout.visible.remove(.whiteboard)
        }
        captionStyle = memory?.savedCaptionStyle() ?? CaptionStyle()
        showsTranscript = memory?.savedShowsTranscript() ?? false
        resumeAt = memory?.savedPosition()
        clockChanged(resumeAt ?? 0)
    }

    /// The panels this recording has.
    public var availablePanels: Set<PanelKind> {
        var panels: Set<PanelKind> = []
        if regions.camera != nil { panels.insert(.camera) }
        if regions.slides != nil { panels.insert(.slides) }
        if !whiteboardTimes.isEmpty { panels.insert(.whiteboard) }
        return panels
    }

    /// Plays or pauses. Playing from the very end starts over.
    public func togglePlaying() {
        if isPlaying {
            player.pause()
            rememberPosition()
            return
        }
        if duration > 0, currentTime >= duration - Self.tick {
            seek(to: 0)
        }
        player.play()
    }

    /// Jumps to a time, exactly, and clamps it to the recording. A seek replaces the saved position.
    public func seek(to seconds: Double) {
        resumeAt = nil
        let target = max(0, duration > 0 ? min(seconds, duration) : seconds)
        clockChanged(target)
        player.seek(
            to: CMTime(seconds: target, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
    }

    /// Jumps forward or back from the current time.
    public func skip(by seconds: Double) {
        seek(to: currentTime + seconds)
    }

    /// Changes the speed, now if playing and at the next play otherwise.
    public func setSpeed(_ newSpeed: Float) {
        speed = newSpeed
        player.defaultRate = newSpeed
        if isPlaying {
            player.rate = newSpeed
        }
    }

    /// Stops playback, the network, and the observers. Call when the window closes.
    public func stop() {
        player.pause()
        rememberPosition()
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
        timeObserver = nil
        observations = []
        #if DEBUG
        if let rateObserver {
            NotificationCenter.default.removeObserver(rateObserver)
        }
        rateObserver = nil
        #endif
        player.replaceCurrentItem(with: nil)
        whiteboard.stop()
    }

    /// Records that a panel has shown a frame.
    func frameShown() {
        hasFrame = true
    }

    private func observe(_ item: AVPlayerItem) {
        let interval = CMTime(seconds: Self.tick, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.clockChanged(time.seconds) }
        }
        observations = [
            player.observe(\.timeControlStatus, options: [.initial]) { [weak self] _, _ in
                Task { @MainActor in self?.statusChanged() }
            },
            item.observe(\.status, options: [.initial]) { [weak self] _, _ in
                Task { @MainActor in self?.itemChanged() }
            },
        ]
        #if DEBUG
        // Finds what stops playback: the reason is the one AVPlayer gives for each rate change.
        let reasonKey = AVPlayer.rateDidChangeReasonKey
        rateObserver = NotificationCenter.default.addObserver(
            forName: AVPlayer.rateDidChangeNotification, object: player, queue: .main
        ) { notification in
            let reason = notification.userInfo?[reasonKey] as? String
            print("Playback rate changed, reason: \(reason ?? "none")")
        }
        #endif
    }

    private func statusChanged() {
        isPlaying = player.timeControlStatus != .paused
        isBuffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
    }

    private func itemChanged() {
        guard let item = player.currentItem else { return }
        switch item.status {
        case .readyToPlay:
            if item.duration.isNumeric {
                duration = item.duration.seconds
            }
            // The saved position waits for the video, so the seek happens once it can play.
            if let target = resumeAt {
                resumeAt = nil
                seek(to: target)
            }
        case .failed:
            let error = item.error as NSError?
            failure = "The video couldn't be loaded (\(error?.domain ?? "unknown error") \(error?.code ?? 0))."
        default:
            break
        }
    }

    /// Saves where playback is, so the recording opens here next time. A saved position the video hasn't reached yet is still the one to keep.
    private func rememberPosition() {
        memory?.save(position: resumeAt ?? currentTime, duration: duration)
    }

    /// Moves the transcript and whiteboard to a time. Observers only hear about real changes.
    private func clockChanged(_ seconds: Double) {
        guard seconds.isFinite else { return }
        currentTime = seconds
        let segment = lastIndex(atOrBefore: seconds, in: segmentStarts)
        if segment != currentSegment {
            currentSegment = segment
        }
        // A hidden whiteboard downloads nothing. It catches up when it's shown.
        guard layout.visible.contains(.whiteboard) else { return }
        let image = lastIndex(atOrBefore: seconds, in: whiteboardTimes)
        if image != currentWhiteboard {
            currentWhiteboard = image
            whiteboard.show(image)
        }
    }
}

/// The match that Next or Previous selects, wrapping at both ends. `matches` are transcript segment indices in time order, and `current` is the selected one, or nil before any is picked. Forward picks the first match after `current`, and backward the last match before it; with nothing picked, forward gives the first match and backward the last. Nil when there are no matches.
func nextMatch(from current: Int?, in matches: [Int], forward: Bool) -> Int? {
    guard let first = matches.first, let last = matches.last else { return nil }
    guard let current else { return forward ? first : last }
    if forward {
        return matches.first { $0 > current } ?? first
    }
    return matches.last { $0 < current } ?? last
}
