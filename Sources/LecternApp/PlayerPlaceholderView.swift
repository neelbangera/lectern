import LecternPlayer
import SwiftUI

/// The player window. Nothing supplies real playback data until T-25, so for now a debug build plays the test lecture in `media/dev/lecture.json` for any recording.
struct PlayerPlaceholderView: View {
    @State private var model: PlayerModel?
    @State private var problem: String?

    var body: some View {
        Group {
            if let model {
                PlayerView(model: model)
            } else {
                ContentUnavailableView(
                    "This recording can't play yet",
                    systemImage: "play.rectangle",
                    description: Text(problem ?? "Real recordings arrive with the library wiring.")
                )
            }
        }
        .frame(minWidth: 900, idealWidth: 1280, minHeight: 560, idealHeight: 760)
        .task {
            #if DEBUG
            do {
                let lecture = try DevelopmentLecture.load()
                let model = PlayerModel(title: lecture.title, info: lecture.info, transcript: lecture.transcript)
                self.model = model
                await DevelopmentPlayerCheck.runIfRequested(model: model)
            } catch {
                problem = (error as? DevelopmentLectureError)?.description
            }
            #endif
        }
    }
}
