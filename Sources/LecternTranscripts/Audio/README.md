# Audio

Gets a lecture's audio ready for the temporary transcript: copies the audio track, compresses it to speech quality, and runs the Parakeet helper (`tools/parakeet/`) on it. Each step runs as a subprocess with an argument array (never a shell), a time limit, and an exit-status check. Nothing here logs a URL, because recording URLs are signed.

| File | Holds |
| --- | --- |
| [AudioFetcher.swift](AudioFetcher.swift) | `AudioFetcher.fetchSpeechAudio(from:into:)`: ffmpeg `-vn -c:a copy` from an https URL or local file, then mono AAC at 32 kbps |
| [ParakeetTranscriber.swift](ParakeetTranscriber.swift) | `ParakeetTranscriber.transcribe(_:into:)`: runs `uv run tools/parakeet/transcribe.py` and turns its JSON segments into `TranscriptSegment` values with source `.parakeet`. Word timings are dropped |
| [ProcessRunner.swift](ProcessRunner.swift) | `ProcessRunning` protocol (injected in tests), `SubprocessRunner` (the real `Process` runner, with a timeout: SIGTERM, then SIGKILL after 5 s), `ProcessEnd` |
| [ToolLocator.swift](ToolLocator.swift) | Finds `ffmpeg` and `uv` on PATH, Homebrew, `/usr/local/bin`, and `~/.local/bin`. Apps from Finder don't inherit the shell PATH |
| [AudioError.swift](AudioError.swift) | `AudioError`: missing tool, timeout, failed step (last stderr line with URLs removed), bad helper output |

The caller owns the output folder. The intermediate audio-track copy is deleted after compression. Time limits: 30 min for the copy, 10 min for compression, 30 min for transcription.

Not exercised yet: the HTTP path. Tests use a made-up URL and a fake runner, so only the argument list is checked.

Tests are in [../../../Tests/LecternTranscriptsTests](../../../Tests/LecternTranscriptsTests/README.md): fake-runner tests for argument arrays, reconnect flags, missing tools, failures, timeouts, and parsing, plus real `/bin/ls` and `/bin/sleep` runs for the runner. `AudioManualRunTests.swift` runs the whole chain on a local lecture when `LECTERN_MANUAL_AUDIO` and `LECTERN_MANUAL_WORK` are set.

## Never

Call Claude or any cloud service, log a recording URL, or put transcript text into errors or logs.
