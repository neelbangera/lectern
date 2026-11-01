# Notes for agents and contributors

## Start here

New session? Read [docs/OVERVIEW.md](docs/OVERVIEW.md) (product and
decisions), [docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md)
(architecture and milestones), [docs/ORCHESTRATION.md](docs/ORCHESTRATION.md)
(task cards and worker rules), and [docs/HANDOFF.md](docs/HANDOFF.md)
(history). Each folder under `Sources/`, `Tests/`, and `tools/` has a README
saying what belongs there; keep it current when you change that folder.

## Browser: Brave only

The owner uses **Brave**, never Google Chrome. Use `brave://extensions` and the
Brave profile at
`~/Library/Application Support/BraveSoftware/Brave-Browser/` when debugging,
testing Google sign-in, or writing setup steps.

## Media stays out of git

Lecture videos, audio, slide images, and transcripts are personal study copies.
Never commit them, and never commit URLs for specific recordings. Keep test
media in an ignored folder or a temporary directory.

## Course material: read only

Slides and Leccap transcripts live in `~/Documents/lecture-transcripts` (the
owner's private `lecture-transcripts` repository). Read from it, `git pull`
first, and never commit, push, or edit files there. Generated context goes in
Lectern's ignored `media/` folder.

## Related project

The browser extension in `../lecture-transcripts-extension` is left as is and
isn't part of Lectern's plans. Its naming rules (`identity-derivation.ts`)
and queue design are worth porting. Leccap findings are in
`docs/LECCAP_NOTES.md`; update that file when you learn something new about
Leccap.

## Build and test

- `swift build`, `swift test` (Swift Testing; XCTest isn't installed).
- `tools/build-app.sh debug && open build/Lectern.app` to run the app.
- The first build in a fresh worktree compiles GRDB (about 8 minutes).
