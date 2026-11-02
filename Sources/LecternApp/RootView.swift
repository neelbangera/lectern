import SwiftUI

/// The main window: banners above whichever screen the app is on.
struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 0) {
            ForEach(app.banners, id: \.self) { banner in
                BannerView(banner: banner)
            }
            screen
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 760, minHeight: 480)
        .task { await app.start() }
    }

    /// The screen for the current phase.
    @ViewBuilder private var screen: some View {
        switch app.phase {
        case .loading:
            ProgressView("Opening your library…")
        case .onboarding:
            if let onboarding = app.onboarding {
                OnboardingView(model: onboarding)
            }
        case .library:
            LibraryView()
        case .failed(let message):
            ContentUnavailableView(
                "Lectern couldn't open its library",
                systemImage: "exclamationmark.triangle",
                description: Text(message)
            )
        }
    }
}
