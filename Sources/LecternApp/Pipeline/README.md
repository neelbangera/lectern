# Pipeline

The background work (T-25): job bodies, their schedule, the database adapters,
and the events the app's banners hear. It lives in the app target because it
calls every other target. Plan: IMPLEMENTATION_PLAN.md §6.

| File | Contents |
| --- | --- |
| `PipelineJob.swift` | `PipelineJob`: each job's queue kind and key, and which sign-in it needs |
| `PipelineWork.swift` | `PipelineWork`: what each job does, what work recordings still need, and the library changes to publish |
| `Pipeline.swift` | `Pipeline` actor (periodic jobs, the run loop, pausing on expiry, failure reports), `PipelineEvents`, and the service and publish event sources on it |
| `BackgroundWork.swift` | `BackgroundWork` (the app's view of it), `LiveBackgroundWork`, `NoBackgroundWork` for development runs and tests |
| `PipelineServices.swift` | `SpeechAudioMaking`, `SpeechTranscribing`, `LibraryPublishing` (fakeable), `WordFrequencies`, `PipelineFolders` |
| `DatabaseStores.swift` | `DatabaseDiscoveryStore`, `DatabaseSlideDeckStore`, the onboarding `LiveLectureCatalog` and its in-memory store |
| `DeckTopics.swift` | Lecture topics from slide decks |
| `VocabularyDeck.swift` | A name for `LecternTranscripts.SlideDeck`, which clashes with `LecternCore.SlideDeck` |

## Flow

- `discover` (launch, then every 3 hours): Canvas and Leccap, then the next
  job for every kept recording (followed course, chosen section, not junk, not
  hidden) without a final transcript.
- `resolve`: product API → cached playback info. Captions present →
  `finalize`; otherwise `fetchAudio` → `transcribe` (Parakeet, cleaned) →
  temporary transcript.
- `checkCaptions` (every 30 minutes): product API again for kept recordings
  from the last 21 days still without captions; captions → `finalize`.
- `finalize`: Leccap's captions, cleaned → final transcript (replaces the
  temporary one, which can never replace it back) → `publish`.
- `syncSlides` per course with a folder (every 3 hours, every 30 minutes in
  the 2 hours before a usual lecture): changed decks rebuild the course
  vocabulary and `publish`, since topics may fill in.
- `publish`: the whole library for followed courses (final transcripts,
  slides and their text, indexes). Files that didn't change make no commit.
  A topic change moves the file. Off until the library folder is set and the
  import is run or skipped.

## Rules

- **Expiry doesn't sign out.** A Leccap expiry or Drive `signInNeeded` sends
  one `sessionExpired` event and pauses that service's kinds; the job goes
  back to the queue without using an attempt. Signing in again in Settings
  resumes them. Cookies and tokens are kept; only the owner's sign-out removes
  them.
- **Errors stored with jobs** have fixed text (`LeccapDiscoveryError`,
  `SlideSyncError`, `GoogleError`, `AudioError`), never a URL or token.
- Files live under Application Support/Lectern: `audio/`, `slides/`,
  `context/` (vocabulary, and the owner's `corrections.tsv`, never
  overwritten).

## Not done

- Owner renames don't move library files; the library uses standard names.
- `needsReview` and file issues from slide sync aren't shown anywhere.
- The course `context/` folder isn't published.
- Publishing reads every slide PDF each time; git skips unchanged files.
