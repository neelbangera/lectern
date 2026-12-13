# Audio

Gets a lecture's audio ready for the temporary transcript: extracts and compresses the audio track to speech quality using Apple's built-in AVFoundation, and runs the Parakeet helper (`tools/parakeet/`) on it using `uv` (auto-downloaded and SHA-256-verified on first use when not already installed). Nothing here logs a URL, because recording URLs are signed.

| File | Holds |
| --- | --- |
| [AudioConverter.swift](AudioConverter.swift) | `AudioConverting` protocol (injected in tests), `AVFoundationAudioConverter`: reads any audio/video asset's audio track with `AVAssetReader` and writes mono 24 kHz 32 kbps AAC `.m4a` with `AVAssetWriter` (no `ffmpeg`) |
| [AudioFetcher.swift](AudioFetcher.swift) | `AudioFetcher.fetchSpeechAudio(from:into:)`: for an https URL, `AudioTrackDownload` first (or passes the URL directly when the file's layout isn't readable), then converts with `AudioConverting` into `speech.m4a` |
| [AudioTrackDownload.swift](AudioTrackDownload.swift) | `AudioTrackDownloading` protocol (injected in tests), `AudioTrackDownload`: fetches only the `moov` index and the audio chunks it lists, 16 range requests at a time, into a sparse file of the full length. About 1 minute for an 80-minute lecture |
| [MP4AudioIndex.swift](MP4AudioIndex.swift) | Pure MP4 reading: box headers, the audio track's chunk ranges from `stco`/`co64`, `stsc`, and `stsz`, and `mergedRanges` |
| [ParakeetTranscriber.swift](ParakeetTranscriber.swift) | `ParakeetTranscriber.transcribe(_:into:)`: finds or auto-installs `uv`, runs `uv run --managed-python tools/parakeet/transcribe.py`, and turns its JSON segments into `TranscriptSegment` values with source `.parakeet`. Word timings are dropped |
| [UvInstaller.swift](UvInstaller.swift) | `UvInstalling` protocol and `UvInstaller` actor: downloads a pinned official Astral `uv` tarball, verifies its SHA-256 digest, and atomically installs `uv` into `~/Library/Application Support/Lectern/bin/uv` |
| [ProcessRunner.swift](ProcessRunner.swift) | `ProcessRunning` protocol (injected in tests), `SubprocessRunner` (the real `Process` runner, with a timeout: SIGTERM, then SIGKILL after 5 s), `ProcessEnd` |
| [ToolLocator.swift](ToolLocator.swift) | Finds CLI tools on PATH, Lectern's managed `bin` directory, Homebrew, `/usr/local/bin`, and `~/.local/bin`. Apps from Finder don't inherit the shell PATH |
| [AudioError.swift](AudioError.swift) | `AudioError`: missing tool, timeout, failed step (last stderr line with URLs removed), bad helper output |

The caller owns the output folder. The temporary sparse `source.mp4` is deleted after conversion. Time limit: 30 min for transcription.

The HTTP path runs only in the manual `manualAudioFetchOverNetwork` test (set `LECTERN_MANUAL_AUDIO_URL`). Other tests use a made-up URL, a fake runner, and a fake `AudioTrackDownloading`.

Tests are in [../../../Tests/LecternTranscriptsTests](../../../Tests/LecternTranscriptsTests/README.md): fake-runner tests for argument arrays, reconnect flags, missing tools, failures, timeouts, and parsing, plus real `/bin/ls` and `/bin/sleep` runs for the runner. `AudioManualRunTests.swift` runs the whole chain on a local lecture when `LECTERN_MANUAL_AUDIO` and `LECTERN_MANUAL_WORK` are set.

## Never

Call Claude or any cloud service, log a recording URL, or put transcript text into errors or logs.
