# tools

Developer and helper scripts that aren't part of the Swift app's code.

| Item | Purpose |
| --- | --- |
| [`build-app.sh`](build-app.sh) | `tools/build-app.sh [debug\|release]`: builds with `swift build` and wraps the binary into `build/Lectern.app` (Info.plist, bundle id `com.neelbangera.lectern`, ad hoc signature), since only Command Line Tools are installed |
| [`make-slide-fixtures.swift`](make-slide-fixtures.swift) | `swift tools/make-slide-fixtures.swift <dir>`: writes the synthetic slide PDFs for `Tests/Fixtures/slides/` with CoreGraphics; no network |
| [parakeet/](parakeet/) | Python helper the app runs for temporary transcripts |
| `migrate-library` (planned, M8) | One-time import of `~/Documents/lecture-transcripts` into `lectern-library`, if not built into the app |
