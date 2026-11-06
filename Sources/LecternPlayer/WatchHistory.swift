import Foundation

/// How far the viewer has got through a recording.
public enum WatchStatus: Hashable, Sendable {
    /// Never played, or played for less than `WatchHistory.startedAfter` seconds.
    case unwatched
    /// Started but not finished. The fraction is how far in, from 0 to 1.
    case inProgress(Double)
    /// Played to the end, or marked watched by the viewer.
    case watched
}

/// Each recording's saved position and watched mark, in UserDefaults. The player writes them; the library reads them.
// UserDefaults is thread-safe, so the struct can be passed between actors.
public struct WatchHistory: @unchecked Sendable {
    /// The UserDefaults key prefixes. The recording id follows each one.
    static let positionKey = "playerPosition.recording."
    private static let watchedKey = "playerWatched.recording."

    /// Seconds played before a recording counts as started.
    static let startedAfter = 30.0
    /// Seconds from the end within which a recording counts as watched: the last 5 minutes.
    static let finishedWithin = 300.0

    private let defaults: UserDefaults

    /// Reads and writes in the given defaults.
    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The status of a recording `duration` seconds long. A watched mark wins over the position.
    public func status(recordingID: Int, duration: TimeInterval) -> WatchStatus {
        if defaults.bool(forKey: Self.watchedKey + "\(recordingID)") {
            return .watched
        }
        guard let position = position(recordingID: recordingID), position >= Self.startedAfter else {
            return .unwatched
        }
        guard duration > 0 else { return .inProgress(0) }
        return Self.isFinished(position: position, duration: duration) ? .watched : .inProgress(min(position / duration, 1))
    }

    /// Marks a recording watched, or unwatched. Unwatched also forgets the position, so it starts from the beginning.
    public func setWatched(_ watched: Bool, recordingID: Int) {
        if watched {
            defaults.set(true, forKey: Self.watchedKey + "\(recordingID)")
        } else {
            defaults.removeObject(forKey: Self.watchedKey + "\(recordingID)")
            defaults.removeObject(forKey: Self.positionKey + "\(recordingID)")
        }
    }

    /// The saved playback position in seconds, or nil when none is saved.
    func position(recordingID: Int) -> Double? {
        defaults.object(forKey: Self.positionKey + "\(recordingID)") as? Double
    }

    /// Saves the playback position, and marks the recording watched once it's within `finishedWithin` of the end.
    func save(position: Double, recordingID: Int, duration: TimeInterval) {
        defaults.set(position, forKey: Self.positionKey + "\(recordingID)")
        if duration > 0, Self.isFinished(position: position, duration: duration) {
            setWatched(true, recordingID: recordingID)
        }
    }

    /// Whether `position` is within 5 minutes of the end. A recording under 10 minutes long needs half of it played instead, so a short clip isn't watched as soon as it starts.
    static func isFinished(position: Double, duration: TimeInterval) -> Bool {
        duration - position <= min(finishedWithin, duration / 2)
    }
}
