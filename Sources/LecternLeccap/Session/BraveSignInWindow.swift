import AppKit
import SwiftUI

/// The small window shown while the owner signs in to UMich in Brave. It waits until the session finds Brave's new sign-in or the owner picks another way.
@MainActor
final class BraveSignInWindow: NSObject {
    /// How waiting ended.
    enum Outcome {
        /// Lectern took the sign-in from Brave.
        case signedIn
        /// The owner asked for Lectern's own sign-in window.
        case signInHere
    }

    private let window: NSWindow
    private var continuation: CheckedContinuation<Outcome, Error>?

    /// Creates the window. `openBrave` opens the sign-in page in Brave again.
    init(openBrave: @escaping @MainActor () -> Void) {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 160),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "Sign in to UMich"
        window.isReleasedWhenClosed = false
        window.delegate = self
        let content = NSHostingView(rootView: BraveSignInView(
            openBrave: openBrave,
            signInHere: { [weak self] in self?.finish(.success(.signInHere)) },
            cancel: { [weak self] in self?.finish(.failure(UMichSignInError.cancelled)) }
        ))
        window.contentView = content
        window.setContentSize(content.fittingSize)
    }

    /// Shows the window and waits. Throws when the owner cancels or closes it.
    func run() async throws -> Outcome {
        window.center()
        window.orderFront(nil)
        return try await withCheckedThrowingContinuation { continuation = $0 }
    }

    /// Brings the window to the front.
    func bringForward() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// Ends `run` once, with `.signedIn` when the sign-in was found.
    func finish(_ result: Result<Outcome, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(with: result)
        window.close()
    }
}

extension BraveSignInWindow: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        finish(.failure(UMichSignInError.cancelled))
    }
}

private struct BraveSignInView: View {
    let openBrave: () -> Void
    let signInHere: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Finish signing in to UMich in Brave.").font(.headline)
            }
            Text("Lectern continues on its own once Brave has the sign-in. That can take about half a minute.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Sign In Here Instead", action: signInHere)
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button("Open Brave Again", action: openBrave).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}
