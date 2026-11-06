import AVFoundation
import LecternCore
import Observation

/// The speed as the viewer reads it, such as "1×" or "1.75×".
func speedText(_ speed: Float) -> String {
    speed.formatted(.number.precision(.fractionLength(0...2))) + "×"
}

/// One lecture's playback: a single `AVPlayer` that every video panel shows, the clock that drives the transcript and whiteboard, and the layout.
@MainActor
@Observable
public final class PlayerModel {
    /// The speeds the viewer can pick.
    public nonisolated static let speeds: [Float] = [1, 1.25, 1.5, 1.75, 2, 2.5, 3]
    /// How often the clock updates, in seconds.
    private static let tick = 0.25
    /// How long the speed note stays over the video after a change.
    private static let speedNoteDuration = Duration.seconds(1)

    /// The speed one step down (negative) or up (positive) from `current`, clamped to the ends of `speeds`. A `current` that isn't in `speeds` steps from the nearest one.
    public nonisolated static func speed(after current: Float, steppingBy step: Int) -> Float {
        let nearest = speeds.indices.min { abs(speeds[$0] - current) < abs(speeds[$1] - current) } ?? 0
        return speeds[min(max(nearest + step, 0), speeds.count - 1)]
    }

    /// Window title.
    public let title: String
    /// The transcript, in time order. `replaceTranscript` swaps it when the final one arrives.
    public private(set) var transcript: [TranscriptSegment]
    /// "Temporary" or "Final" for the transcript, or nil when it has no label.
    private(set) var transcriptLabel: String?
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
    /// The chosen playback speed. A change is saved for the course when the model has a memory.
    public private(set) var speed: Float = 1
    /// The speed shown over the video just after a change, such as "1.75×", or nil once it has faded.
    private(set) var speedNote: String?
    /// The volume, from 0 to 1. A change is saved for every recording when the model has a memory.
    public private(set) var volume: Float = 1
    /// Whether the sound is muted. The volume is kept under mute, so unmuting returns to it. Mute isn't saved.
    public private(set) var isMuted = false
    /// Whether the transcript sidebar is open. Closed by default; the choice is saved for every recording when the model has a memory.
    public var showsTranscript = false {
        didSet { memory?.save(showsTranscript: showsTranscript) }
    }
    /// Whether the transcript's search field has the cursor, so single-key shortcuts stay out of the way of typing.
    var isTypingSearch = false
    /// Bumped to open the transcript and put the cursor in its search field.
    private(set) var searchRequest = 0
    /// The panel that focus mode shows alone, or nil when focus mode is off. Focus is never saved, so leaving it restores the layout as it was.
    public private(set) var focusedPanel: PanelKind? {
        didSet { clockChanged(currentTime) }
    }

    /// Whether focus mode is on: only the big panel shows, with no transcript.
    public var isFocused: Bool { focusedPanel != nil }

    /// Whether and how captions show on the big panel. A change is saved for every recording when the model has a memory.
    public var captionStyle = CaptionStyle() {
        didSet { memory?.save(captionStyle: captionStyle) }
    }

    /// Opens the transcript and asks it to focus its search field. Leaves focus mode, which hides the transcript.
    func requestSearch() {
        focusedPanel = nil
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

    @ObservationIgnored private var segmentStarts: [Double]
    @ObservationIgnored private let whiteboardTimes: [Double]
    @ObservationIgnored private let memory: PlayerMemory?
    /// The saved position, until the video is ready and playback has moved there.
    @ObservationIgnored private var resumeAt: Double?
    @ObservationIgnored private var currentWhiteboard: Int?
    /// Clears the speed note. A newer change cancels it, so the note stays for a second after the last one.
    @ObservationIgnored private var speedNoteTask: Task<Void, Never>?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    /// The media-key and Now Playing hooks, set up while the model is open. Hooks live in NowPlaying.swift.
    @ObservationIgnored var nowPlaying: NowPlaying?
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
        speed = memory?.savedSpeed() ?? 1
        player.defaultRate = speed
        // The volume is saved for every recording. Restoring it doesn't save it again.
        volume = memory?.savedVolume().map { min(max($0, 0), 1) } ?? 1
        player.volume = volume
        clockChanged(resumeAt ?? 0)
        // Headphone and media-key commands reach Lectern on purpose, so the Now Playing entry exists from the start.
        nowPlaying = NowPlaying { [weak self] command in self?.perform(command) }
        publishNowPlaying()
    }

    /// The panels this recording has.
    public var availablePanels: Set<PanelKind> {
        var panels: Set<PanelKind> = []
        if regions.camera != nil { panels.insert(.camera) }
        if regions.slides != nil { panels.insert(.slides) }
        if !whiteboardTimes.isEmpty { panels.insert(.whiteboard) }
        return panels
    }

    /// The panel focus mode would show: the big one, or the first panel the recording has when the big one is missing. Nil when the recording has no panels.
    private var bigPanel: PanelKind? {
        if availablePanels.contains(layout.big) { return layout.big }
        return PanelKind.allCases.first { availablePanels.contains($0) }
    }

    /// Whether focus mode can be turned on. A recording with no panels has nothing to focus.
    public var canFocus: Bool { bigPanel != nil }

    /// Turns focus mode on, showing only the big panel, or turns it off. The saved layout is never changed, so turning it off restores the layout as it was.
    public func toggleFocus() {
        if isFocused {
            focusedPanel = nil
        } else {
            focusedPanel = bigPanel
        }
    }

    /// The panels as they're shown now. In focus mode that's the focused panel alone, full size, with no transcript. Otherwise it's the layout.
    func frames(in size: CGSize) -> PlayerFrames {
        guard let focusedPanel else {
            return layout.frames(in: size, available: availablePanels, showsTranscript: showsTranscript)
        }
        var focused = layout
        focused.big = focusedPanel
        focused.visible = [focusedPanel]
        return focused.frames(in: size, available: [focusedPanel], showsTranscript: false)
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
        publishNowPlaying()
    }

    /// Jumps forward or back from the current time.
    public func skip(by seconds: Double) {
        seek(to: currentTime + seconds)
    }

    /// Where "Skip to start" jumps, or nil when it isn't offered. Offered only for an unstarted recording, before the class starts. See `skipToStartTarget`.
    public var skipToStartTime: Double? {
        skipToStartTarget(in: transcript, at: currentTime, savedPosition: memory?.savedPosition())
    }

    /// Changes the speed, now if playing and at the next play otherwise. A change is saved for the course and shown over the video for a second.
    public func setSpeed(_ newSpeed: Float) {
        let changed = newSpeed != speed
        speed = newSpeed
        player.defaultRate = newSpeed
        if isPlaying {
            player.rate = newSpeed
        }
        publishNowPlaying()
        memory?.save(speed: newSpeed)
        if changed {
            showSpeedNote()
        }
    }

    /// Sets the volume from 0 to 1, clamped, and saves it for every recording. A volume above zero unmutes.
    public func setVolume(_ newVolume: Float) {
        volume = min(max(newVolume, 0), 1)
        player.volume = volume
        if volume > 0 {
            isMuted = false
            player.isMuted = false
        }
        memory?.save(volume: volume)
    }

    /// Mutes or unmutes the sound. The volume is kept, and mute isn't saved.
    public func toggleMute() {
        isMuted.toggle()
        player.isMuted = isMuted
    }

    /// Shows the speed over the video, and hides it again after a moment.
    private func showSpeedNote() {
        speedNote = speedText(speed)
        speedNoteTask?.cancel()
        speedNoteTask = Task { [weak self] in
            try? await Task.sleep(for: Self.speedNoteDuration)
            guard !Task.isCancelled else { return }
            self?.speedNote = nil
        }
    }

    /// Stops playback, the network, and the observers. Call when the window closes.
    public func stop() {
        player.pause()
        rememberPosition()
        speedNoteTask?.cancel()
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
        nowPlaying?.stop()
        nowPlaying = nil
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
        publishNowPlaying()
    }

    private func itemChanged() {
        guard let item = player.currentItem else { return }
        switch item.status {
        case .readyToPlay:
            if item.duration.isNumeric {
                duration = item.duration.seconds
            }
            publishNowPlaying()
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

    /// Whether the whiteboard is on screen now: alone in focus mode, or shown in the layout.
    private var showsWhiteboard: Bool {
        if let focusedPanel { return focusedPanel == .whiteboard }
        return layout.visible.contains(.whiteboard)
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
        guard showsWhiteboard else { return }
        let image = lastIndex(atOrBefore: seconds, in: whiteboardTimes)
        if image != currentWhiteboard {
            currentWhiteboard = image
            whiteboard.show(image)
        }
    }

    /// Swaps in a transcript that replaces the one the player opened with, such as the final one after a temporary one. The position stays put, and the current line is picked again for it.
    public func replaceTranscript(_ newTranscript: [TranscriptSegment], state: TranscriptState) {
        transcript = newTranscript
        transcriptLabel = switch state {
        case .temporary: "Temporary"
        case .final: "Final"
        case .none: nil
        }
        segmentStarts = newTranscript.map(\.start)
        clockChanged(currentTime)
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
