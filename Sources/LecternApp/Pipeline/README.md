# Pipeline

The background work (T-25): job bodies, their schedule, the database adapters,
and the events the app's banners hear. It lives in the app target because it
calls every other target. Plan: IMPLEMENTATION_PLAN.md §6.

| File | Contents |
| --- | --- |
| `PipelineJob.swift` | `PipelineJob`: each job's queue kind and key, and which sign-in it needs |
| `PipelineWork.swift` | `PipelineWork`: what each job does, what work recordings still need, and the library changes to publish |
| `Pipeline.swift` | `Pipeline` actor (periodic jobs, the run loop, pausing on expiry, failure reports, retrying failed jobs after an hour), `PipelineEvents`, and the service and publish event sources on it |
| `BackgroundWork.swift` | `BackgroundWork` (the app's view of it), `LiveBackgroundWork`, `NoBackgroundWork` for development runs and tests |
| `PipelineServices.swift` | `SpeechAudioMaking`, `SpeechTranscribing`, `LibraryPublishing` (fakeable), `WordFrequencies`, `PipelineFolders` |
| `SlideReview.swift` | `SlideReview`: one slide sync's review for a course (decks whose names need a check, files that didn't sync), made from `SlideSyncReport` |
| `DatabaseStores.swift` | `DatabaseDiscoveryStore`, `DatabaseSlideDeckStore`, the onboarding `LiveLectureCatalog` and its in-memory store |
| `DeckTopics.swift` | Lecture topics from slide decks |
| `PublishTopics.swift` | `PublishTopics`: the owner's `topics.tsv`, which titles published recordings and holds some back |
| `VocabularyDeck.swift` | A name for `LecternTranscripts.SlideDeck`, which clashes with `LecternCore.SlideDeck` |

## Flow

- `discover` (launch, then every 3 hours): Canvas and Leccap, then the next
  job for every kept recording (followed course, chosen section, not junk, not
  hidden) without a final transcript.
- `resolve`: product API → cached playback info. Captions present →
  `finalize`; otherwise `fetchAudio` (from the player's video cache when the
  whole recording is there) → `transcribe` (Parakeet, cleaned) →
  temporary transcript.
- `checkCaptions` (every 30 minutes): product API again for kept recordings
  from the last 21 days still without captions; captions → `finalize`.
  Recordings more than 2 days old are asked about only every 6 hours
  (`CaptionCheckLog`, in memory, so each is asked once after launch).
- `finalize`: Leccap's captions, cleaned → final transcript (replaces the
  temporary one, which can never replace it back) → `publish`.
- `syncSlides` per course with a folder (every 3 hours, every 30 minutes in
  the 2 hours before a usual lecture): changed decks rebuild the course
  vocabulary and `publish`, since topics may fill in. Every sync sends its
  review (decks to check, files that didn't sync) to the app's banners.
- `publish`: the whole library for followed courses (final transcripts,
  slides and their text, indexes). Files that didn't change make no commit.
  A topic change, or an owner rename (which becomes the topic), moves the
  file with `git mv`. Each cycle (at most a minute apart) compares the renames
  with the last check and queues a publish when they changed; the publish runs
  after the 60 s debounce. The course's
  `context/glossary.txt` and `corrections.tsv` are published too. `context/topics.tsv`
  (recording id, tab, topic) titles recordings whose Leccap titles have no
  topic, and the topic `-` keeps one out of the repository. Extras without a
  number, such as review sessions, are published under their title. Off until
  the library folder is set and the import is run or skipped.

## Rules

- **Expiry doesn't sign out.** A Leccap expiry or Drive `signInNeeded` sends
  one `sessionExpired` event and pauses that service's kinds; the job goes
  back to the queue without using an attempt. Signing in again in Settings
  resumes them. Cookies and tokens are kept; only the owner's sign-out removes
  them.
- **Errors stored with jobs** have fixed text (`LeccapDiscoveryError`,
  `SlideSyncError`, `GoogleError`, `AudioError`), never a URL or token.
- Files live under Application Support/Lectern: `audio/`, `slides/`,
  `context/` (vocabulary, and the owner's `corrections.tsv`, which the rebuild
  never overwrites).

## Not done

- Slide reviews are kept in memory: after a relaunch they come back with the
  first sync, which runs once Google is signed in.
- Publishing reads every slide PDF each time; git skips unchanged files.
