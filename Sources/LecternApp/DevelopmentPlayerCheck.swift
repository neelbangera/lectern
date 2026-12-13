#if DEBUG
import AVFoundation
import AppKit
import Foundation
import LecternPlayer

/// With `LECTERN_DEV_PLAYER_CHECK` set, opens the test lecture at launch, plays it muted in a floating window through timed steps, writes the timings to standard error, and quits. `docs/PLAYER_NOTES.md` records the results.
@MainActor
enum DevelopmentPlayerCheck {
    /// The environment variable that turns the check on.
    private static let launchVariable = "LECTERN_DEV_PLAYER_CHECK"
    /// How long each panel arrangement plays, in seconds.
    private static let stepSeconds = 20

    /// Whether this launch runs the check.
    static var isRequested: Bool { ProcessInfo.processInfo.environment[launchVariable] != nil }

    /// Runs the check on an open player, when requested.
    static func runIfRequested(model: PlayerModel) async {
        guard isRequested else { return }
        model.player.isMuted = true
        // The check's seeks measure the video, so unanswered sample questions mustn't stop them.
        model.quiz?.isOn = false
        if ProcessInfo.processInfo.environment[launchVariable] == "soak" {
            return await soak(model: model)
        }
        if ProcessInfo.processInfo.environment[launchVariable] == "cache" {
            return await cache(model: model)
        }
        let opened = ContinuousClock.now
        await wait { model.duration > 0 }
        log("ready to play: \(milliseconds(since: opened)) ms; duration \(Int(model.duration)) s")
        await wait { model.hasFrame }
        log("first frame: \(milliseconds(since: opened)) ms")
        floatPlayerWindow(title: model.title)

        model.togglePlaying()
        await wait { model.player.timeControlStatus == .playing }
        log("playing: \(milliseconds(since: opened)) ms")

        for time in [1800.0, 3600, 120, 600] {
            let started = ContinuousClock.now
            await model.player.seek(to: CMTime(seconds: time, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            await wait { model.player.timeControlStatus == .playing }
            let landed = model.player.currentTime().seconds
            log("seek to \(Int(time)) s: \(milliseconds(since: started)) ms, landed \(String(format: "%.3f", landed)) s")
            try? await Task.sleep(for: .seconds(4))
            log("shot seek-\(Int(time))")
        }

        let all = model.layout.visible
        for (name, panels) in [
            ("all", all),
            ("slides only", Set([PanelKind.slides])),
            ("camera and slides", Set([PanelKind.camera, .slides])),
            ("all again", all),
        ] {
            model.layout.visible = panels
            log("step begin: \(name)")
            try? await Task.sleep(for: .seconds(stepSeconds))
            log("shot \(name)")
            try? await Task.sleep(for: .seconds(1))
            log("step end: \(name)")
            logState(model)
        }

        model.layout.big = .camera
        try? await Task.sleep(for: .seconds(2))
        log("shot camera big")
        model.layout.big = .whiteboard
        try? await Task.sleep(for: .seconds(4))
        log("shot whiteboard big")
        model.layout.big = .slides

        model.setSpeed(2)
        log("step begin: all at 2x")
        let before = model.player.currentTime().seconds
        try? await Task.sleep(for: .seconds(stepSeconds))
        log("step end: all at 2x")
        logState(model)
        log("2x advanced \(String(format: "%.1f", model.player.currentTime().seconds - before)) s in \(stepSeconds) s")
        log("done")
        try? await Task.sleep(for: .seconds(1))
        NSApp.terminate(nil)
    }

    /// Plays at 3× while the recording downloads, logging every 30 s whether playback waited, with a seek to the middle after a minute, until the whole file is on disk.
    private static func cache(model: PlayerModel) async {
        let opened = ContinuousClock.now
        log("downloaded at open: \(model.isDownloaded)")
        await wait { model.hasFrame }
        log("first frame: \(milliseconds(since: opened)) ms")
        floatPlayerWindow(title: model.title)
        model.setSpeed(3)
        model.togglePlaying()
        var waitedTicks = 0
        var ticks = 0
        while !model.isDownloaded {
            // The window closing cancels this task, and the model's download with it.
            guard (try? await Task.sleep(for: .milliseconds(250))) != nil else {
                log("window closed before the download finished")
                NSApp.terminate(nil)
                return
            }
            ticks += 1
            if model.player.timeControlStatus == .waitingToPlayAtSpecifiedRate { waitedTicks += 1 }
            if ticks == 240 {
                let started = ContinuousClock.now
                let target = model.duration / 2
                model.seek(to: target)
                await wait { model.player.currentTime().seconds > target + 1 }
                log("seek to middle played after \(milliseconds(since: started)) ms")
            }
            if ticks % 120 == 0 {
                log("t=\(ticks / 4) s position \(Int(model.currentTime)) s, waited \(Double(waitedTicks) / 4) s so far")
            }
        }
        log("downloaded: \(milliseconds(since: opened) / 1000) s; playback waited \(Double(waitedTicks) / 4) s in total")
        log("done")
        NSApp.terminate(nil)
    }

    /// Plays for 10 minutes, toggling a panel every 15 s, to catch playback stopping by itself.
    private static func soak(model: PlayerModel) async {
        await wait { model.hasFrame }
        model.togglePlaying()
        await wait { model.player.timeControlStatus == .playing }
        for step in 1...40 {
            model.layout.toggle(.camera)
            try? await Task.sleep(for: .seconds(15))
            log("step \(step)")
            logState(model)
        }
        log("done")
        NSApp.terminate(nil)
    }

    /// Reports whether playback is moving and how the stream is doing. Error events give only their code, since their fields can hold the URL.
    private static func logState(_ model: PlayerModel) {
        let player = model.player
        guard let item = player.currentItem else { return log("no item") }
        let now = player.currentTime().seconds
        let ahead = item.loadedTimeRanges.map(\.timeRangeValue)
            .first { $0.containsTime(player.currentTime()) }
            .map { $0.end.seconds - now } ?? 0
        let events = item.accessLog()?.events ?? []
        let errors = (item.errorLog()?.events ?? []).map { "\($0.errorDomain) \($0.errorStatusCode)" }
        log("state t=\(Int(now)) status=\(player.timeControlStatus.rawValue) rate=\(player.rate) reason=\(player.reasonForWaitingToPlay?.rawValue ?? "-") ahead=\(Int(ahead)) s keepUp=\(item.isPlaybackLikelyToKeepUp) stalls=\(events.reduce(0) { $0 + $1.numberOfStalls }) bytes=\(events.reduce(0) { $0 + $1.numberOfBytesTransferred }) errors=\(errors)")
    }

    /// Keeps the window visible for a true CPU reading, without taking focus from whatever the owner is doing, and reports its number for window screenshots.
    private static func floatPlayerWindow(title: String) {
        guard let window = NSApp.windows.first(where: { $0.title == title }) else {
            return log("no window found")
        }
        window.level = .floating
        window.orderFrontRegardless()
        log("window \(window.windowNumber)")
        log("window size \(Int(window.frame.width))x\(Int(window.frame.height))")
    }

    private static func wait(until condition: @MainActor () -> Bool) async {
        while !condition() {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    private static func milliseconds(since start: ContinuousClock.Instant) -> Int {
        let elapsed = start.duration(to: .now).components
        return Int(elapsed.seconds) * 1000 + Int(elapsed.attoseconds / 1_000_000_000_000_000)
    }

    private static func log(_ line: String) {
        FileHandle.standardError.write(Data("[player] \(line)\n".utf8))
    }
}
#endif
