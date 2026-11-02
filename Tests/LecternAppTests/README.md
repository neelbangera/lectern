# LecternAppTests

Unit tests for the app layer in `Sources/LecternApp`: banner rules, view models,
and section choices. Tests use fake services, temporary folders, and throwaway
`UserDefaults` suites. They never sign in and never use the network. The
SwiftUI views are checked by hand.

- `AppBannerTests`: which banners show for a given app state.
- `NewSectionBannerTests` (in `AppBannerTests.swift`): the new-section banner, its text, and its order.
- `OfferedSectionsTests`: the saved record of discussion sections the owner was offered.
- `Fixtures.swift`: fake courses and sections, an offered-record helper, and throwaway `UserDefaults` suites.
