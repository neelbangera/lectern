# Audio

Gets a lecture's audio ready for the temporary transcript: copies the audio track, compresses it to speech quality, and runs the Parakeet helper (`tools/parakeet/`) on it. Each step runs as a subprocess with an argument array (never a shell), a time limit, and an exit-status check. Nothing here logs a URL, because recording URLs are signed.

| File | Holds |
| --- | --- |
| [AudioFetcher.swift](AudioFetcher.swift) | `AudioFetcher.fetchSpeechAudio(from:into:)`: for an https URL, `AudioTrackDownload` first (or ffmpeg on the URL when the file's layout isn't readable); then ffmpeg `-vn -c:a copy`, then mono AAC at 32 kbps |
| [AudioTrackDownload.swift](AudioTrackDownload.swift) | `AudioTrackDownloading` protocol (injected in tests), `AudioTrackDownload`: fetches only the `moov` index and the audio chunks it lists, 16 range requests at a time, into a sparse file of the full length. About 1 minute for an 80-minute lecture, where ffmpeg reading the whole file took about 40 |
| [MP4AudioIndex.swift](MP4AudioIndex.swift) | Pure MP4 reading: box headers, the audio track's chunk ranges from `stco`/`co64`, `stsc`, and `stsz`, and `mergedRanges` |
| [ParakeetTranscriber.swift](ParakeetTranscriber.swift) | `ParakeetTranscriber.transcribe(_:into:)`: runs `uv run tools/parakeet/transcribe.py` and turns its JSON segments into `TranscriptSegment` values with source `.parakeet`. Word timings are dropped |
| [ProcessRunner.swift](ProcessRunner.swift) | `ProcessRunning` protocol (injected in tests), `SubprocessRunner` (the real `Process` runner, with a timeout: SIGTERM, then SIGKILL after 5 s), `ProcessEnd` |
| [ToolLocator.swift](ToolLocator.swift) | Finds `ffmpeg` and `uv` on PATH, Homebrew, `/usr/local/bin`, and `~/.local/bin`. Apps from Finder don't inherit the shell PATH |
| [AudioError.swift](AudioError.swift) | `AudioError`: missing tool, timeout, failed step (last stderr line with URLs removed), bad helper output |

The caller owns the output folder. The intermediate audio-track copy is deleted after compression. Time limits: 30 min for the copy, 10 min for compression, 30 min for transcription.

The HTTP path runs only in the manual `manualAudioFetchOverNetwork` test (set `LECTERN_MANUAL_AUDIO_URL`). Other tests use a made-up URL, a fake runner, and a fake `AudioTrackDownloading`.

Tests are in [../../../Tests/LecternTranscriptsTests](../../../Tests/LecternTranscriptsTests/README.md): fake-runner tests for argument arrays, reconnect flags, missing tools, failures, timeouts, and parsing, plus real `/bin/ls` and `/bin/sleep` runs for the runner. `AudioManualRunTests.swift` runs the whole chain on a local lecture when `LECTERN_MANUAL_AUDIO` and `LECTERN_MANUAL_WORK` are set.

## Never

Call Claude or any cloud service, log a recording URL, or put transcript text into errors or logs.
