# tools

Developer and helper scripts that aren't part of the Swift app's code. No
code yet.

| Item | Purpose |
| --- | --- |
| `build-app.sh` (planned, M0) | Builds with `swift build` and wraps the binary into `Lectern.app` (Info.plist, icon, bundle id), since only Command Line Tools are installed |
| [parakeet/](parakeet/) | Python helper the app runs for temporary transcripts |
| `migrate-library` (planned, M8) | One-time import of `~/Documents/lecture-transcripts` into `lectern-library`, if not built into the app |
