#if DEBUG
import AppKit
import Foundation
import LecternCore
import LecternLeccap
import SwiftUI

/// The debug-only Dev menu.
struct DevelopmentCommands: Commands {
    let app: AppModel
    let playerWindow: PlayerWindowState

    var body: some Commands {
        CommandMenu("Dev") {
            Button("Check UMich Session") {
                Task { await DevelopmentSessionCheck.run(session: app.environment.umich) }
            }
            OpenTestLectureButton(playerWindow: playerWindow)
        }
    }
}

/// Opens the test lecture, which works with no courses in the library.
private struct OpenTestLectureButton: View {
    @Environment(\.openWindow) private var openWindow
    let playerWindow: PlayerWindowState

    var body: some View {
        Button("Open Test Lecture") {
            playerWindow.recordingID = DevelopmentLecture.windowValue
            openWindow(id: "player")
        }
    }
}

/// Opens the test lecture at launch for `DevelopmentPlayerCheck`.
struct DevelopmentPlayerLaunch: ViewModifier {
    @Environment(\.openWindow) private var openWindow
    @Environment(PlayerWindowState.self) private var playerWindow

    func body(content: Content) -> some View {
        content.task {
            if DevelopmentPlayerCheck.isRequested {
                playerWindow.recordingID = DevelopmentLecture.windowValue
                openWindow(id: "player")
            }
        }
    }
}

/// Runs discovery on the real session without saving anything, and reports course codes and recording counts. Every course in the list counts as followed for this run.
@MainActor
enum DevelopmentSessionCheck {
    /// Keeps first-contact sitekeys for later checks in this run.
    private static let store = DevelopmentDiscoveryStore()
    /// With this variable set, the check signs in if it must, runs at launch, and quits the app after it, with no alert.
    private static let launchVariable = "LECTERN_DEV_SESSION_CHECK"
    private static var quitsAfterReport: Bool { ProcessInfo.processInfo.environment[launchVariable] != nil }

    /// Runs the check at launch when `LECTERN_DEV_SESSION_CHECK` is set.
    static func runIfRequested(session: any UMichSession) async {
        guard quitsAfterReport else { return }
        log("Signed in at launch: \(session.isSignedIn)")
        do {
            try await session.signIn()
            await run(session: session)
        } catch {
            log("Sign-in stopped: \(error)")
        }
        NSApp.terminate(nil)
    }

    /// Runs the check, then writes the report to standard error and shows it.
    static func run(session: any UMichSession) async {
        guard let session = session as? UMichWebSession else {
            return report("This run uses a stub session. Quit, and open the app without LECTERN_DEV_HOME.")
        }
        var lines: [String] = []
        do {
            let new = try await LeccapDiscovery(fetcher: LoggingFetcher(base: session.fetcher), store: store).discover()
            lines.append("Discovery finished with \(new.count) new recordings.")
        } catch {
            lines.append("Discovery stopped: \(error)")
        }
        for (course, recordings) in await store.summary() {
            lines.append("\(course.code): \(recordings.count) recordings")
            for recording in recordings.sorted(by: { $0.start < $1.start }) {
                let number = recording.number.map(String.init) ?? "-"
                let section = recording.section ?? "-"
                lines.append("  \(recording.kind) \(number), section \(section), \(recording.isJunk ? "junk" : recording.topic ?? "no topic")")
            }
        }
        lines.append(await plainURLSessionResult(session: session))
        report(lines.joined(separator: "\n"))
    }

    /// Whether Leccap answers `URLSession` with the WebView's cookies, for `docs/LECCAP_NOTES.md`. The result names no cookie or URL.
    private static func plainURLSessionResult(session: UMichWebSession) async -> String {
        guard let sitekey = await store.summary().map(\.course.sitekey).first(where: { !$0.isEmpty }),
              let url = URL(string: "https://leccap.engin.umich.edu/leccap/site/\(sitekey)") else {
            return "URLSession check skipped: no sitekey yet."
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieAcceptPolicy = .never
        let urlSession = URLSession(configuration: configuration)
        var request = URLRequest(url: url)
        request.httpShouldHandleCookies = false
        request.allHTTPHeaderFields = HTTPCookie.requestHeaderFields(
            with: await session.cookies().filter { $0.domain.hasSuffix("umich.edu") }
        )
        do {
            let (data, response) = try await urlSession.data(for: request)
            let http = response as? HTTPURLResponse
            let count = (try? parseSitePage(html: String(decoding: data, as: UTF8.self)).recordings.count) ?? 0
            let mitigated = http?.value(forHTTPHeaderField: "cf-mitigated") ?? "none"
            return "URLSession: status \(http?.statusCode ?? 0), recordings parsed \(count), cf-mitigated \(mitigated)"
        } catch {
            return "URLSession: request failed"
        }
    }

    /// Writes one line to standard error, which isn't buffered.
    fileprivate nonisolated static func log(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }

    /// Writes the report to standard error and shows it in an alert.
    private static func report(_ text: String) {
        log(text)
        guard !quitsAfterReport else { return }
        let alert = NSAlert()
        alert.messageText = "UMich session check"
        alert.informativeText = String(text.prefix(1500))
        alert.runModal()
    }
}

/// Logs each request's host, status, and size. Paths and queries stay out of the log, because they can name a recording.
private struct LoggingFetcher: LeccapSessionFetcher {
    let base: any LeccapSessionFetcher

    func fetch(_ url: URL) async throws -> FetchedResponse {
        do {
            let response = try await base.fetch(url)
            DevelopmentSessionCheck.log(
                "fetch \(url.host ?? "?") -> \(response.statusCode), ended on \(response.finalURL?.host ?? "?"), \(response.body.count) bytes"
            )
            return response
        } catch {
            DevelopmentSessionCheck.log("fetch \(url.host ?? "?") -> \(error)")
            throw error
        }
    }
}

/// Keeps one development run's discovery results in memory, and treats every course as followed.
private actor DevelopmentDiscoveryStore: DiscoveryStore {
    private var courses: [Int: Course] = [:]
    private var recordings: [Int: [Recording]] = [:]

    func course(id: Int) -> Course? {
        courses[id] ?? Course(id: id, code: "", slug: "", term: "", termSlug: "", sitekey: "", isFollowed: true)
    }

    func recordings(courseID: Int) -> [Recording] {
        recordings[courseID] ?? []
    }

    func upsertCourse(_ course: Course) {
        courses[course.id] = course
    }

    func upsertRecordings(_ fresh: [Recording]) {
        for recording in fresh {
            var saved = recordings[recording.courseID, default: []]
            saved.removeAll { $0.id == recording.id }
            saved.append(recording)
            recordings[recording.courseID] = saved
        }
    }

    /// Each course seen so far with its recordings, in code order.
    func summary() -> [(course: Course, recordings: [Recording])] {
        courses.values.sorted { $0.code < $1.code }.map { ($0, recordings[$0.id] ?? []) }
    }
}
#endif
