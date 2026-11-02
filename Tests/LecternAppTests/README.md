# LecternAppTests

Unit tests for the app layer in `Sources/LecternApp`: banner rules, view models,
renames, library settings, and section choices. Tests use fake services,
temporary folders, and throwaway `UserDefaults` suites. They never sign in and
never use the network. The SwiftUI views are checked by hand.

- `AppBannerTests`: which banners show for a given app state.
- `NewSectionBannerTests` (in `AppBannerTests.swift`): the new-section banner, its text, and its order.
- `OfferedSectionsTests`: the saved record of discussion sections the owner was offered.
- `LibrarySettingsTests`: the library folder and GitHub repository checks, and what `AppModel` saves.
- `LibraryRenameTests`: trimming and clearing a rename, and the list and the store after a rename (a throwaway database in a temporary folder).
- `Fixtures.swift`: fake courses, sections, and recordings, an offered-record helper, a temporary-folder helper, and throwaway `UserDefaults` suites.
