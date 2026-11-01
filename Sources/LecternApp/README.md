# LecternApp

The SwiftUI application: the only target that draws UI. It wires the other
targets together. Plan: IMPLEMENTATION_PLAN.md §10.

## Owns

- **App entry** and lifecycle (launch checks for `ffmpeg`, `uv`, `git`;
  starting the worker).
- **Onboarding:** UMich sign-in → pick courses → pick discussion section per
  course → Google sign-in and slide folders → first discovery progress.
- **Library window:** sidebar of courses, list of lectures and the chosen
  section's discussions with standard names, transcript state (temporary or
  final), "Show hidden", "Show all sections".
- **Player window:** hosts `LecternPlayer` views and remembers layout per
  course.
- **Settings:** followed courses, discussion section, slide folder, library
  path, sign-out, open `lectern-library` on GitHub.
- **Banners:** new course or section needs a choice, UMich or Google sign-in
  expired, publishing failing.
- **Sign-in windows:** hosts the WebKit view from `LecternLeccap` and the
  Google sign-in from `LecternSlides`.

## Doesn't own

Networking, parsing, storage, or transcript logic; those live in the other
targets. Views call into them through small view models.

## Notes

- Built with `swift build`, then wrapped into `Lectern.app` by
  `tools/build-app.sh` (Info.plist, icon, bundle id).
- Keyboard shortcuts: space, arrows, 1/2/3 for panels, as in Leccap.
