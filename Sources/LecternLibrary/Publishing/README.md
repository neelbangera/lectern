# Publishing

Writes library files into the `lectern-library` checkout, commits them, and pushes to the remote (T-22). Format and the sync rules: [COURSE_REPO.md](../../../../docs/COURSE_REPO.md), "Syncing".

| File | Types |
| --- | --- |
| `LibraryChange.swift` | `LibraryChange` (an entry, another file, the indexes, or a file already written, such as the import's) |
| `LibraryPublisher.swift` | `LibraryPublisher` actor (`submit(_:)`), and `LibraryPublishError` |
| `GitProcess.swift` | `GitProcess`: runs `/usr/bin/git` with an argument array, never through a shell |

## Rules

- **Batches:** changes submitted together, or within the debounce period, become one commit. A commit's subject names what changed (`Add ...`, `Rename ... to ...`), taken from `git diff --cached --name-status`.
- **What's published:** an entry only when its transcript is final (Leccap text, no Parakeet) and a discussion is in the course's chosen section. Index files list only what's published.
- **Renames:** `LibraryChange.entry(_:renamedFrom:)` moves the old file with `git mv` first.
- **Paths:** only plain relative paths inside the library. No `..`, no hidden parts, no audio or video. Transcripts in `lectures/` and `discussions/` go through `.entry`, never `.file`.
- **Offline:** a failed push waits through `retryDelays`, then gives up. The commit stays in the checkout, and the next `submit` pushes it.
- **Outcome:** the optional `report` callback hears each batch's end: nil, or the error. The app keeps only that it failed.
- **Clock and sleep:** injected, so tests run without real waits.
- **Callers:** pass the full entry list to `.indexes`. The publisher doesn't read the database and doesn't remove files.

## Tests

[LibraryPublisherTests.swift](../../../../Tests/LecternLibraryTests/LibraryPublisherTests.swift) pushes to a bare repository in a temporary folder ([PublishingTestSupport.swift](../../../../Tests/LecternLibraryTests/PublishingTestSupport.swift)), never to a real remote.
