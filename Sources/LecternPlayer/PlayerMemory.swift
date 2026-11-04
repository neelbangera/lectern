import Foundation

/// What the player remembers for one recording, in UserDefaults: its course's layout, which every recording of the course shares, and the recording's playback position.
// UserDefaults is thread-safe, so the struct can be passed between actors.
public struct PlayerMemory: @unchecked Sendable {
    /// The UserDefaults key prefixes. The course or recording id follows each one.
    private static let layoutKey = "playerLayout.course."
    private static let positionKey = "playerPosition.recording."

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

    /// The playback position saved for the recording, in seconds, or nil when none is saved.
    func savedPosition() -> Double? {
        defaults.object(forKey: Self.positionKey + "\(recordingID)") as? Double
    }

    /// Saves the recording's playback position in seconds.
    func save(position: Double) {
        defaults.set(position, forKey: Self.positionKey + "\(recordingID)")
    }
}
