import LecternPlayer
import SwiftUI

/// The Playback menu: every player action with its key. The items act on the player window when it's focused, and are disabled otherwise.
/// The items show their keys in their titles and bind no shortcut, so the player's own keys keep working while a search is typed.
struct PlaybackCommands: Commands {
    @FocusedValue(\.playbackTarget) private var target: PlaybackTarget?

    var body: some Commands {
        CommandMenu("Playback") {
            ForEach(KeyHelp.entries) { entry in
                Button("\(entry.title) (\(entry.keys))") {
                    target?.perform(entry.action)
                }
                .disabled(target?.isEnabled(entry.action) != true)
            }
        }
    }
}
