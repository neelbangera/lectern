import AppKit
import LecternCore
import LecternPlayer
import Observation
import SwiftUI

/// The player window's recording. The app keeps one player window, so the library and the player's "Next" card both change this, and the window loads what it names.
@MainActor
@Observable
final class PlayerWindowState {
    /// The recording the window plays, or the Dev menu's test lecture value. Nil until something opens one.
    var recordingID: Int?
}

/// The recording offered after the one playing: its id and standard name.
struct PlayerUpNext: Sendable {
    let id: Int
    let displayName: String
}

/// The player window for the recording it's given: its playback info from the cache or the product API, and its best transcript. Near the end, it offers the course's next unwatched recording. In a debug build, the Dev menu's window value plays the test lecture in `media/dev/lecture.json`.
struct PlayerPlaceholderView: View {
    @Environment(AppModel.self) private var app
    @Environment(PlayerWindowState.self) private var playerWindow
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @State private var model: PlayerModel?
    /// The recording's course, whose colour tints the controls and the current transcript line.
    @State private var courseID: Int?
    @State private var problem: String?
    /// The recording after the one playing, offered near its end.
    @State private var upNext: PlayerUpNext?

    var body: some View {
        Group {
            if let model {
                PlayerView(model: model)
                    .tint(courseID.map(app.courseColor))
                    .overlay(alignment: .bottomTrailing) {
                        if let upNext {
                            UpNextCard(model: model, next: upNext, play: { playNext(upNext) })
                                .id(upNext.id)
                                .padding(24)
                        }
                    }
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
        .task(id: playerWindow.recordingID) { await load() }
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

    /// Replaces this window's recording with the next one, which loads in place.
    private func playNext(_ next: PlayerUpNext) {
        playerWindow.recordingID = next.id
    }

    /// Stops the recording showing and loads the one the window names, or the test lecture in a debug build. Each await checks for cancellation, so a recording replaced mid-load never shows.
    private func load() async {
        model?.stop()
        model = nil
        upNext = nil
        problem = nil
        guard let recordingID = playerWindow.recordingID else {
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
            guard !Task.isCancelled else { return }
            courseID = content.courseID
            model = PlayerModel(
                title: content.title, info: content.info, transcript: content.transcript,
                transcriptState: content.transcriptState, memory: content.memory
            )
            let next = try? await app.nextRecording(after: recordingID)
            guard !Task.isCancelled else { return }
            upNext = next
        } catch {
            guard !Task.isCancelled else { return }
            problem = UserMessage.text(for: error)
        }
    }
}

/// The card near the end of a recording: "Next", its name, and a Play button. A 10 s countdown plays it unless the owner cancels, and a seek back cancels it too.
private struct UpNextCard: View {
    let model: PlayerModel
    let next: PlayerUpNext
    let play: () -> Void
    @State private var cancelled = false
    @State private var secondsLeft = 10

    /// Within the last 30 s of the recording, the end included.
    private var nearEnd: Bool {
        model.duration > 0 && model.currentTime >= model.duration - 30
    }

    /// The countdown runs near the end, until the owner cancels it.
    private var counting: Bool {
        nearEnd && !cancelled
    }

    var body: some View {
        Group {
            if nearEnd {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Next: \(next.displayName)")
                        .font(.headline)
                        .lineLimit(2)
                    if counting {
                        Text("Playing in \(secondsLeft) s")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    HStack {
                        Button("Play", systemImage: "play.fill", action: play)
                            .buttonStyle(.borderedProminent)
                        if counting {
                            Button("Cancel") { cancelled = true }
                                .buttonStyle(.bordered)
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: 320, alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                .task(id: counting) { await countDown() }
            }
        }
        .onChange(of: nearEnd) { _, inWindow in
            // A seek back out of the last 30 s ends the cancel, so the next pass near the end counts down again.
            if !inWindow { cancelled = false }
        }
    }

    /// Counts down from 10 s, then plays the next recording. Leaving the card (a seek back, or a cancel) ends the task before it plays.
    private func countDown() async {
        guard counting else { return }
        secondsLeft = 10
        while secondsLeft > 0 {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            secondsLeft -= 1
        }
        play()
    }
}
