import AppKit
import LecternCore
import LecternPlayer
import SwiftUI

/// The player window for one recording: its playback info from the cache or the product API, and its best transcript. In a debug build, the Dev menu's window value plays the test lecture in `media/dev/lecture.json`.
struct PlayerPlaceholderView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    /// The recording to play, or the Dev menu's test lecture value.
    let recordingID: Int?
    @State private var model: PlayerModel?
    /// The recording's course, whose colour tints the controls and the current transcript line.
    @State private var courseID: Int?
    @State private var problem: String?

    var body: some View {
        Group {
            if let model {
                PlayerView(model: model)
                    .tint(courseID.map(app.courseColor))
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
        .toolbar {
            // A labelled back button, so it reads as "leave this video", not a second copy of the red close button.
            ToolbarItem(placement: .navigation) {
                Button(action: backToLibrary) {
                    Label("Library", systemImage: "chevron.left")
                        .labelStyle(.titleAndIcon)
                }
                .help("Close this video and go back to the library. Your place is saved. (⌘W)")
            }
        }
        .task(id: recordingID) { await load() }
        .onDisappear { model?.stop() }
    }

    /// Closes this window and brings the library forward, opening it again if it was closed.
    private func backToLibrary() {
        if let library = NSApp.windows.first(where: { $0.identifier?.rawValue.hasPrefix("main") == true }) {
            library.makeKeyAndOrderFront(nil)
        } else {
            openWindow(id: "main")
        }
        dismiss()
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
            courseID = content.courseID
            model = PlayerModel(
                title: content.title, info: content.info, transcript: content.transcript,
                transcriptState: content.transcriptState, memory: content.memory
            )
        } catch {
            problem = UserMessage.text(for: error)
        }
    }
}
