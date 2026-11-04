# LecternWorker

Runs everything that happens in the background, reliably and in order. Plan:
IMPLEMENTATION_PLAN.md §6.

## Files

| File | Contents |
| --- | --- |
| `RetryPolicy.swift` | `RetryPolicy`: exponential backoff with a cap and a maximum number of failed runs |
| `JobRunner.swift` | `JobRunner`: recovers interrupted jobs at launch and runs due jobs, one at a time per kind, with an injectable executor and pause check; `JobPaused` puts a job back without using an attempt |
| `JobScheduler.swift` | `PeriodicJob`, `JobScheduler`: queues periodic jobs when they come due |
| `ToolChecks/` | `ToolCheck`: launch check for `ffmpeg`, `uv`, and `git` (required) and `soffice` (optional), with an injected lookup. See its README |

The queue itself (rows, dedupe, claims) is in `LecternLibrary`'s database
folder. The job bodies and their schedule are in `Sources/LecternApp/Pipeline/`,
which can reach every target.

## Owns

- **Durable job queue** stored in the local database (via
  `LecternLibrary`), with retries, exponential backoff, and deduplication.
  Modeled on the extension's Go uploader queue.
- **Jobs:**
  - `discover(course)`: new recordings from the course site page
  - `resolve(recording)`: product API → playback info
  - `fetchAudio(recording)`: download and compress the audio track
  - `transcribeTemp(recording)`: Parakeet helper + cleanup → temporary
    transcript
  - `checkCaptions(recording)`: re-check until Leccap's captions are ready
  - `finalizeTranscript(recording)`: clean Leccap captions → final,
    replacing the temporary one
  - `syncSlides(course)`: Google Drive folder → new or changed slides
  - `publish(change)`: write to `lectern-library`, commit, push
- **Scheduling:** on launch, every few hours, and extra slide checks before
  each course's usual lecture time. `JobScheduler` queues each periodic job when
  it comes due. The app's `Pipeline` actor runs a cycle about every 30 seconds
  while the app is open. Nothing runs when the app is closed; no launch agent in v1.
- **Filtering:** skips hidden sections and junk recordings.

## Doesn't own

The job bodies (what each job does) are in `Sources/LecternApp/Pipeline/`. They
call `LecternLeccap`, `LecternTranscripts`, `LecternSlides`, and `LecternLibrary`.
