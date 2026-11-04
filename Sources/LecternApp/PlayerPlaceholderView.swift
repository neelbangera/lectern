import LecternCore
import LecternPlayer
import SwiftUI

/// The player window for one recording: its playback info from the cache or the product API, and its best transcript. In a debug build, the Dev menu's window value plays the test lecture in `media/dev/lecture.json`.
struct PlayerPlaceholderView: View {
    @Environment(AppModel.self) private var app
    /// The recording to play, or the Dev menu's test lecture value.
    let recordingID: Int?
    @State private var model: PlayerModel?
    @State private var problem: String?

    var body: some View {
        Group {
            if let model {
                PlayerView(model: model)
            } else if let problem {
                ContentUnavailableView(
                    "This recording can't play",
                    systemImage: "play.rectangle",
                    description: Text(problem)
                )
            } else {
                ProgressView("Loading the recording…")
            }
        }
        .frame(minWidth: 900, idealWidth: 1280, minHeight: 560, idealHeight: 760)
        .task(id: recordingID) { await load() }
        .onDisappear { model?.stop() }
    }

    /// Loads the recording, or the test lecture in a debug build.
    private func load() async {
        guard let recordingID else {
            problem = "No recording was chosen."
            return
        }
        #if DEBUG
        if recordingID == DevelopmentLecture.windowValue {
            do {
                let lecture = try DevelopmentLecture.load()
                let model = PlayerModel(title: lecture.title, info: lecture.info, transcript: lecture.transcript)
                self.model = model
                await DevelopmentPlayerCheck.runIfRequested(model: model)
            } catch {
                problem = (error as? DevelopmentLectureError)?.description
            }
            return
        }
        #endif
        do {
            let content = try await app.playerContent(recordingID: recordingID)
            model = PlayerModel(
                title: content.title, info: content.info, transcript: content.transcript,
                transcriptState: content.transcriptState, memory: content.memory
            )
        } catch {
            problem = UserMessage.text(for: error)
        }
    }
}
