import SwiftUI

/// Stands in for the player window until the player (T-11) exists.
struct PlayerPlaceholderView: View {
    var body: some View {
        ContentUnavailableView(
            "The player isn't built yet",
            systemImage: "play.rectangle",
            description: Text("Playback arrives with the player window.")
        )
        .frame(minWidth: 480, minHeight: 320)
    }
}
