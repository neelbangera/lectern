import Foundation

/// What the player remembers for one recording, in UserDefaults: its course's layout and playback speed, which every recording of the course shares, the recording's playback position, the caption style, and the volume, which every recording shares.
// UserDefaults is thread-safe, so the struct can be passed between actors.
public struct PlayerMemory: @unchecked Sendable {
    /// The layout's key prefix; the course id follows it. Positions are kept by `WatchHistory`.
    private static let layoutKey = "playerLayout.course."
    /// The playback speed's key prefix; the course id follows it.
    private static let speedKey = "playerSpeed.course."
    /// The caption style's key. One style covers every course.
    private static let captionStyleKey = "playerCaptionStyle"
    /// Whether the transcript sidebar is open. One choice covers every course.
    private static let showsTranscriptKey = "playerShowsTranscript"
    /// The volume's key. One volume covers every course.
    private static let volumeKey = "playerVolume"

    private let defaults: UserDefaults
    private let courseID: Int
    private let recordingID: Int

    /// Remembers in the given defaults for a recording of a course.
    public init(defaults: UserDefaults, courseID: Int, recordingID: Int) {
        self.defaults = defaults
        self.courseID = courseID
        self.recordingID = recordingID
    }

    /// The layout the viewer saved for the course, or nil when none is saved.
    func savedLayout() -> PlayerLayout? {
        guard let data = defaults.data(forKey: Self.layoutKey + "\(courseID)") else { return nil }
        return try? JSONDecoder().decode(PlayerLayout.self, from: data)
    }

    /// Saves the layout for the course.
    func save(layout: PlayerLayout) {
        guard let data = try? JSONEncoder().encode(layout) else { return }
        defaults.set(data, forKey: Self.layoutKey + "\(courseID)")
    }

    /// The playback speed the viewer last chose for a course, or nil when none is saved or the saved value isn't one of `PlayerModel.speeds`.
    public static func savedSpeed(courseID: Int, defaults: UserDefaults) -> Float? {
        let key = speedKey + "\(courseID)"
        guard defaults.object(forKey: key) != nil else { return nil }
        let speed = Float(defaults.double(forKey: key))
        return PlayerModel.speeds.contains(speed) ? speed : nil
    }

    /// The playback speed saved for the course, or nil; see `savedSpeed(courseID:defaults:)`.
    func savedSpeed() -> Float? {
        Self.savedSpeed(courseID: courseID, defaults: defaults)
    }

    /// Saves the playback speed for the course.
    func save(speed: Float) {
        defaults.set(Double(speed), forKey: Self.speedKey + "\(courseID)")
    }

    /// The saved caption style, or nil when none is saved or it can't be read.
    func savedCaptionStyle() -> CaptionStyle? {
        guard let data = defaults.data(forKey: Self.captionStyleKey) else { return nil }
        return try? JSONDecoder().decode(CaptionStyle.self, from: data)
    }

    /// Saves the caption style for every recording.
    func save(captionStyle: CaptionStyle) {
        guard let data = try? JSONEncoder().encode(captionStyle) else { return }
        defaults.set(data, forKey: Self.captionStyleKey)
    }

    /// Whether the viewer left the transcript open, or nil when they never chose.
    func savedShowsTranscript() -> Bool? {
        defaults.object(forKey: Self.showsTranscriptKey) as? Bool
    }

    /// Saves whether the transcript is open, for every recording.
    func save(showsTranscript: Bool) {
        defaults.set(showsTranscript, forKey: Self.showsTranscriptKey)
    }

    /// The volume the viewer last chose, from 0 to 1, or nil when none is saved.
    func savedVolume() -> Float? {
        guard defaults.object(forKey: Self.volumeKey) != nil else { return nil }
        return Float(defaults.double(forKey: Self.volumeKey))
    }

    /// Saves the volume for every recording.
    func save(volume: Float) {
        defaults.set(Double(volume), forKey: Self.volumeKey)
    }

    /// The playback position saved for the recording, in seconds, or nil when none is saved.
    func savedPosition() -> Double? {
        WatchHistory(defaults: defaults).position(recordingID: recordingID)
    }

    /// Saves the recording's playback position in seconds, marking it watched near the end of `duration`.
    func save(position: Double, duration: TimeInterval) {
        WatchHistory(defaults: defaults).save(position: position, recordingID: recordingID, duration: duration)
    }
}
