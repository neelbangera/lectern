import Foundation
import MediaPlayer

/// A command from the media keys, headphones, or the Now Playing widgets, for the player to carry out.
enum RemoteCommand: Sendable {
    case play
    case pause
    case toggle
    /// Jumps by this many seconds, back when negative.
    case skip(by: Double)
    /// Jumps to this time, in seconds.
    case seek(to: Double)
}

/// The Now Playing info for a lecture: its title, its length once known, and where playback is, moving at `rate` (0 when paused). The position stays inside the length.
func nowPlayingInfo(title: String, duration: Double, elapsed: Double, rate: Double) -> [String: Any] {
    let hasDuration = duration.isFinite && duration > 0
    var position = elapsed.isFinite ? max(elapsed, 0) : 0
    if hasDuration {
        position = min(position, duration)
    }
    var info: [String: Any] = [
        MPMediaItemPropertyTitle: title,
        MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
        MPNowPlayingInfoPropertyPlaybackRate: rate,
    ]
    if hasDuration {
        info[MPMediaItemPropertyPlaybackDuration] = duration
    }
    return info
}

/// The lecture's Now Playing entry. Its remote command handlers send commands to the player, and its info shows in Control Center and on the Touch Bar. `stop()` removes the handlers and the info.
@MainActor
final class NowPlaying {
    /// Carries a command out on the main actor.
    private let perform: @MainActor @Sendable (RemoteCommand) -> Void
    /// Each registered command with the token that removes its handler.
    private var registrations: [(command: MPRemoteCommand, token: Any)]

    init(perform: @escaping @MainActor @Sendable (RemoteCommand) -> Void) {
        self.perform = perform
        registrations = Self.register(perform: perform)
    }

    /// Shows the info in Control Center and to the media keys.
    func update(_ info: [String: Any]) {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// Removes the handlers and the info, so the media keys go back to other apps.
    func stop() {
        for registration in registrations {
            registration.command.removeTarget(registration.token)
        }
        registrations = []
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    /// Registers the handlers for the six commands. These closures are built outside the main actor, because MediaPlayer calls them on its own thread.
    nonisolated private static func register(
        perform: @escaping @MainActor @Sendable (RemoteCommand) -> Void
    ) -> [(command: MPRemoteCommand, token: Any)] {
        let center = MPRemoteCommandCenter.shared()
        center.skipForwardCommand.preferredIntervals = [NSNumber(value: 10)]
        center.skipBackwardCommand.preferredIntervals = [NSNumber(value: 10)]
        return [
            listen(center.playCommand, perform: perform) { _ in RemoteCommand.play },
            listen(center.pauseCommand, perform: perform) { _ in RemoteCommand.pause },
            listen(center.togglePlayPauseCommand, perform: perform) { _ in RemoteCommand.toggle },
            listen(center.skipForwardCommand, perform: perform) { _ in RemoteCommand.skip(by: 10) },
            listen(center.skipBackwardCommand, perform: perform) { _ in RemoteCommand.skip(by: -10) },
            listen(center.changePlaybackPositionCommand, perform: perform) { event in
                guard let event = event as? MPChangePlaybackPositionCommandEvent else { return nil }
                return RemoteCommand.seek(to: event.positionTime)
            },
        ]
    }

    /// Enables one command with a handler. The handler turns the event into a command and sends it to the main actor. A nil command reports that the command failed.
    nonisolated private static func listen(
        _ command: MPRemoteCommand,
        perform: @escaping @MainActor @Sendable (RemoteCommand) -> Void,
        making make: @escaping @Sendable (MPRemoteCommandEvent) -> RemoteCommand?
    ) -> (command: MPRemoteCommand, token: Any) {
        command.isEnabled = true
        let token = command.addTarget { event in
            guard let remote = make(event) else { return .commandFailed }
            Task { @MainActor in perform(remote) }
            return .success
        }
        return (command, token)
    }
}

extension PlayerModel {
    /// Carries out a command from the media keys as the player's own controls would. Play and pause do nothing when the player is already in that state.
    func perform(_ command: RemoteCommand) {
        switch command {
        case .play:
            if !isPlaying { togglePlaying() }
        case .pause:
            if isPlaying { togglePlaying() }
        case .toggle:
            togglePlaying()
        case .skip(let seconds):
            skip(by: seconds)
        case .seek(let seconds):
            seek(to: seconds)
        }
    }

    /// Updates the Now Playing info with the title, length, position, and rate. Called on play, pause, seek, and speed change, not on every tick.
    func publishNowPlaying() {
        nowPlaying?.update(nowPlayingInfo(
            title: title,
            duration: duration,
            elapsed: currentTime,
            rate: isPlaying ? Double(speed) : 0
        ))
    }
}
