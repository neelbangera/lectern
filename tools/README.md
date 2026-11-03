# tools

Developer and helper scripts that aren't part of the Swift app's code.

| Item | Purpose |
| --- | --- |
| [`build-app.sh`](build-app.sh) | `tools/build-app.sh [debug\|release]`: builds with `swift build` and wraps the binary into `build/Lectern.app` (Info.plist, bundle id `com.neelbangera.lectern`, ad hoc signature), since only Command Line Tools are installed. Adds the Google client ID and redirect scheme from the ignored `~/Documents/lectern/media/dev/google-oauth.json`; with no config it warns and builds anyway |
| [`run-dev.sh`](run-dev.sh) | `tools/run-dev.sh [folder]`: builds the debug app and opens it with `LECTERN_DEV_HOME` set, so it uses a separate database and fake sample courses. With no folder it makes a new temporary one and prints it; pass that folder to relaunch on the same database. Quit the app first, since each run opens a new instance |
| [`make-slide-fixtures.swift`](make-slide-fixtures.swift) | `swift tools/make-slide-fixtures.swift <dir>`: writes the synthetic slide PDFs for `Tests/Fixtures/slides/` with CoreGraphics; no network |
| [parakeet/](parakeet/) | Python helper the app runs for temporary transcripts |
| [`export-cleanup-tables.py`](export-cleanup-tables.py) | `uv run tools/export-cleanup-tables.py` from the repo root: writes the bundled English word list (`Sources/LecternTranscripts/Resources/en-zipf.tsv`, from wordfreq 3.1.1) and the two parity tables in `Tests/Fixtures/cleanup/` (wordfreq and rapidfuzz 3.14.6). Needs network once, for uv to install the pinned packages |
| `migrate-library` (planned, M8) | One-time import of `~/Documents/lecture-transcripts` into `lectern-library`, if not built into the app |
