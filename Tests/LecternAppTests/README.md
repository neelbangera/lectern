# LecternAppTests

Unit tests for the app layer in `Sources/LecternApp`: banner rules, view models,
renames, library settings, section choices, tool checks, and background events.
Tests use fake services, temporary folders, and throwaway `UserDefaults` suites.
They never sign in, never use the network, and never look up the Mac's tools (a
fake lookup is passed in). The SwiftUI views are checked by hand.

- `AppBannerTests`: which banners show for a given app state.
- `AppUpdaterTests`: semantic version comparison, GitHub Release JSON parsing and HTTPS host checks, GitHub SHA-256 digest verification, `.dmg` extraction, and `AppModel` update banner behavior.
- `NewSectionBannerTests` (in `AppBannerTests.swift`): the new-section banner, its text, and its order.
- `OfferedSectionsTests`: the saved record of discussion sections the owner was offered.
- `PublishStateTests`: a publish's outcome sets the app's publish state, with no error text kept.
- `PublishFailureBannerTests`: a failed publish shows the publish banner.
- `CourseColorTests`: the first-unused default colour for new courses, wrapping once all twelve are used, and saving and loading the choices.
- `LibrarySettingsTests`: the library folder and GitHub repository checks, and what `AppModel` saves.
- `LibraryShortNameTests`: the row name without the course code (one course on show) or `Untitled`, renames shown as written, and the transcript note only for unfinished transcripts.
- `LibraryWeekGroupTests`: rows grouped into Sunday-first weeks in order, titled This Week, Last Week, or the days (with the year for another year).
- `LibraryRenameTests`: trimming and clearing a rename, and the list and the store after a rename (a throwaway database in a temporary folder).
- `ServiceBannerTests`: the tool, job, and session banners: when each shows, their order, and their fixed text, with no URL, token, cookie, or path.
- `ServiceStateTests`: session-expired and job-failed events, what sign-in and sign-out clear, and dismissing the job banner.
- `ToolCheckTests`: the launch tool check with a fake lookup; a missing LibreOffice shows no banner.
- `LibraryEmptyStateTests`: which courses the library lists, from a throwaway database.
- `PlayerLogicTests`: `LecternPlayer`'s time lookup, seek bar placement, crop regions and placement, panel layout, dragging, the whiteboard's default, and the transcript label, plus reading the test lecture config. They're here because that target has no test target of its own; the model's two tests make no network request. `VideoCacheTests`: the cache trim rule, hashed file names, byte ranges, and which range downloads next; `manualWholeVideoDownload` downloads the test lecture whole when `LECTERN_MANUAL_VIDEO=1` is set (about 13 minutes).
- `PlayerMemoryTests`: a course's saved layout opens its other recordings, stays with its course, and beats Leccap's hidden whiteboard; a recording's position opens where it was left, and a seek replaces it. Each test uses a throwaway defaults suite and opens new models to check the restore.
- `PlayerSpeedTests`: the speed choices, `<`/`>` stepping that clamps at 1× and 3×, a course's saved speed opening its other recordings, a speed that isn't a choice being ignored, and the speed note. Each test uses a throwaway defaults suite.
- `PlayerFocusVolumeTests`: focus shows only the big panel and leaving it restores the layout and frames (the saved layout is untouched), a recording with no panels can't focus, opening the search leaves focus, a volume saved for one course opens every recording, a volume outside 0 to 1 is clamped, and mute keeps the volume without saving it. Each test uses a throwaway defaults suite.
- `NowPlayingTests`: the Now Playing info: title, length, position kept inside the length, rate (0 when paused), and the length key left out while the length is unknown.
- `QuizSessionTests`: `crossedCheckpoint` (normal play, 3× speed, a seek over a checkpoint, jumping back, finished ids, questions off) and `QuizSession` with scripted fake graders: a blank answer is ignored, partial then sufficient allows Continue (with the excerpt sent), Show Answer after two tries, Skip records `.skipped` exactly once, a grader error is retried, turning questions off skips the open one, and the development grader's eight-word rule.
- `PlayerQuizTests`: a player with an attached quiz pauses and opens a checkpoint that playback crosses (and play can't resume), a seek over or onto an unanswered one goes through, a seek while one is open closes it without ending it and plays, a finished or off quiz doesn't pause, Replay This Part closes it and it opens again when reached, and Q turns questions off and skips the open one. The video URL is never loaded.
- `QuizServiceTests`: `QuizService` on a fake store and writer: a saved quiz for the same transcript isn't written again, a changed fingerprint is rewritten with the question model (Opus by default), two requests at once write once, a transcript under 4 minutes or empty isn't written, and cancelling the only request stops the write. The grader wrapper uses the model chosen when each answer is sent, and the settings' defaults. `AppModel.attachQuiz`: questions off attaches nothing and calls nothing, a saved quiz attaches with its finished questions, a writer error shows "Questions unavailable: " with `ClaudeError`'s text, a short recording says why, and a written quiz records outcomes. `ClaudeCodeCheck` with no install and with a failing run. No real Claude call.
- `QuizFakes.swift`: the made-up transcript and quiz, `FakeQuizStore`, `FakeQuizWriter` (counts writes and their models), `fakeQuizService`, and `FakeQuizzes` (the default in `makeTestModel`).
- `KeyHelpTests`: `KeyHelp.entries` has no two entries with the same key, it has one entry for each `PlayerAction`, `PlayerFKeyAction` separates `F`, `⇧F`, `⌃⌘F`, and `⌘F`, and `FullScreenWindow.Hook` routes them cleanly without stealing typing or other windows.
- `VimKeysTests`: `ListHighlight.moved`, the j and k step, clamps at both ends, starts at an end with no highlight, and stays put in a one-item or empty list; `KeyHelp.libraryEntries` and `KeyHelp.transcriptEntries` have no duplicate keys.
- `PlayerWindowStateTests`: the player window's recording is saved, so the window macOS reopens on relaunch loads it again, and clearing it is saved too. It uses a throwaway defaults suite.
- `MiniPlayerTests`: the saved mini player panel restores, slides when nothing is saved or the saved panel is whiteboard, saves under `miniPlayerPanel`, and falls back to a panel the recording has. Each test uses a throwaway defaults suite.
- `WatchFilterTests`: watch status from saved positions and marks (watched only within 5 minutes of the end), and the Lectures, Discussions, and Unwatched only filters.
- `LibraryCalendarTests`: the calendar's month grid in whole weeks, recordings grouped by their Detroit day, and short names.
- `LibraryLengthTests`: length text (zero, under a minute, minutes, hours), time left for started recordings at 1×, the length and time-left label, and the unwatched count.
- `LibraryTimeLeftSpeedTests`: time left at a course's saved speed (1× and 2× text, `1.75×`, rounding to whole minutes, under a minute, not started gives nothing), the length label with it, and rows carrying the saved speed from a throwaway defaults suite.
- `NextToWatchTests`: `LibraryListing.nextToWatch`: an in-progress recording beats an earlier unwatched one, the oldest in-progress or unwatched wins, watched recordings and none left give nil, hidden and junk are left out, and same-day ties go by id.
- `ArrivalsTests`: which library rows count as arrivals between two snapshots (new, transcript became final, unchanged, hidden, and the first snapshot after launch), the notifications switch's default, and notification titles.
- `PlayerContentTests`: a real recording's `playerContent` carries its transcript state, and a player built from it shows the label. The database is a temporary file, and playback comes from a stub that makes no request.
- `TranscriptSwapTests`: `replaceTranscript` keeps the position and picks the current line of the final transcript, and replacing with no lines clears the current line and the label while keeping the time.
- `TranscriptSearchNavigationTests`: `nextMatch`, the transcript search's Next and Previous rule: wrapping at both ends, no selection yet, a selection outside the matches, a single match, and no matches.
- `ClassStartTests`: `classStart`, where the class starts: nil for an empty transcript and for speech that starts at once, five minutes of repeated "Okay." before speech, repeats counted as duplicates whatever their case or punctuation, and `skipToStartTarget`, offered only for an unstarted recording before the class start. The lines are invented.
- `ImportPublishTests`: files the import wrote reach the publisher that turning publishing on hands to the pipeline.
- `PipelineTests`: the job bodies on an in-memory database with fake Leccap, ffmpeg, Parakeet, Drive, and publisher: which recordings get work, the temporary → final swap, the caption window and its six-hour check for older recordings, expiry from Leccap and Drive, publishing and moving a file when its topic fills in, deck topics, job identities, the pre-lecture slide schedule, pausing on expiry, `wake` ending the idle wait, the store adapters, and `UserMessage`.
- `RenameAndVocabularyPublishTests`: an owner rename becomes the topic and moves the published file, a rename queues a publish once, and the course's `context/` glossary and corrections are published.
- `SlideReviewTests`: a slide sync reports decks whose names need a check and files that didn't sync, and the review's banner text.
- `PipelineFakes.swift`: those fakes and `PipelineHarness`.
- `FakeServices.swift`: scripted publish and service events, fake UMich and Google sign-ins, and `makeTestModel` (its background work and quiz service are optional).
- `Fixtures.swift`: fake courses, sections, and recordings, an offered-record helper, a temporary-folder helper, and throwaway `UserDefaults` suites.
