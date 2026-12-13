# LecternApp

The SwiftUI application: the only target that draws UI. It wires the other
targets together. Plan: IMPLEMENTATION_PLAN.md §10.

The sign-ins, course discovery, and background work are behind small
protocols. Real runs use the real UMich and Google sessions, the real catalog,
and the pipeline in `Pipeline/` (see its README); development runs use stubs
with fake sample courses and no background work (below).

## Files

| File | Contents |
| --- | --- |
| `LecternApp.swift` | `@main` `LecternApp`: the main window, the one player window (a `Window`, so opening a recording replaces the one it shows; `PlayerWindowState` is shared through the environment), Settings |
| `PlaybackCommands.swift` | `PlaybackCommands`: the Playback menu, one item per `KeyHelp.entries` key, acting on the focused player window through `FocusedValues.playbackTarget` and disabled when no player window is focused |
| `AppModel.swift` | `AppModel`: phase (loading, onboarding, library, failed), courses, sign-in state, library settings, the launch tool check, background events, the notices after each library update (`watchLibraryUpdates`), Settings actions |
| `AppNotifications.swift` | `Arrival`, `AppNotifications`: which followed recordings are new or got a final transcript between two library snapshots (`arrivals`, pure), the notification titles, and posting them through `UNUserNotificationCenter` when the Settings switch is on |
| `ServiceEvents.swift` | `ServiceEvent` (session expired, job failed repeatedly, slide review), `SignInService`, `ServiceEventSource`; `UnavailableServiceEvents` |
| `CourseColor.swift` | `CourseColor`: the twelve course colours (light and dark shades), the first-unused default for new courses, saved in UserDefaults by course id |
| `LibrarySettings.swift` | `LibrarySettings`: the library folder and GitHub repository, checked and saved in UserDefaults; `LibrarySettingsError` |
| `AppEnvironment.swift` | `AppEnvironment`: database path, services, event sources, background work, tool lookup, and the lecture quiz service for this run; `live`, `current()`, `supportFolder`, `quizFolder` |
| `QuizService.swift` | `QuizProviding` (what the player window needs from the quiz), `QuizStoring` (`QuizStore`'s calls, so tests can fake it), and `QuizService`: the saved quiz while its transcript fingerprint matches, otherwise one written with the question model and effort and saved; one write per recording and transcript however many callers wait, cancelled when the last one stops waiting; nothing for transcripts under 4 minutes |
| `QuizSettings.swift` | `QuizSettings` (Pause for questions, the grading and question models and efforts in UserDefaults, with readers that work from any task), `SettingsQuizGrader` (reads the grading model and effort when each answer is sent), `ClaudeCodeCheck` (Settings' check: finds the CLI, then a tiny Haiku call) |
| `Pipeline/` | The background jobs, their schedule, the database adapters, and their events. See its README |
| `UserMessage.swift` | `UserMessage`: fixed banner and form text for errors (including `ClaudeError`'s); unknown errors get a generic message |
| `ImportModel.swift`, `ImportView.swift` | The one-time `lecture-transcripts` import from Settings: dry run, review, then write and publish |
| `LibraryStore.swift` | `LibraryStore` actor: runs `LocalDatabase` calls off the main thread, opens the file on first use; `lectureSlideText`, the text of the deck that goes with a lecture by publishing's rule (first deck covering its number) |
| `SignInServices.swift` | `UMichSession`, `GoogleDriveSession`, `LectureCatalog` protocols; `SlideFolder`, `CatalogCourse`, `ServiceError`; `GoogleWebSession` and the debug `DevelopmentDriveCheck`; `UMichWebSession`'s conformance; unavailable stand-ins for real runs |
| `RootView.swift` | Banners above whichever screen the phase shows |
| `AppBanner.swift` | `AppBanner` (which banners apply, including `updateAvailable`) and `BannerView` |
| `AppUpdater.swift` | `AppVersion`, `AvailableRelease`, `GitHubReleaseParser`, `SHA256Checksum`, `UpdateChecking`, `NoUpdateChecker`, and `GitHubAppUpdater`: checks GitHub Releases, verifies the `.dmg` against GitHub's SHA-256 asset digest, mounts and extracts `Lectern.app`, atomically swaps the bundle, and relaunches |
| `LibraryListing.swift` | `LibraryRow`, `LibraryListing.rows`: standard names or renames, watch status, length, section, hidden, kind, and unwatched filters, newest first, each row carrying its course's saved playback speed (`savedSpeed`, read from `defaults`); `durationText`, `timeLeftText` (at 1×, plus the faster time at a saved speed other than 1×), `lengthLabel`, and `unwatchedCount` for the row captions and sidebar badges; `nextToWatch` for Play Next and the player's Next card |
| `LibraryModel.swift` | `LibraryModel`: the selected course's recordings, the filters, unwatched counts, the sidebar's per-course unwatched count (visible recordings only), mark watched, hide, and rename |
| `LibraryCalendar.swift` | Month-grid logic for the calendar: the days of a month in whole weeks, recordings grouped by local day, short names such as `Lecture 16` |
| `LibraryCalendarView.swift` | The library as a month calendar: each recording on its day, with its course's colour and number when several courses share it, marked unwatched, started, or watched; click to open, right-click for the list's menu, ⌘← and ⌘→ change month |
| `LibraryView.swift` | Sidebar with All Courses (the default: every followed course on one list or calendar, each in its own colour) and each course (right-click for its Colour menu, a badge with its unwatched count), List or Calendar switch (remembered), recordings list grouped by week with clickable watch marks (click to mark watched or unwatched) (click or right-click a week's title to mark the whole week watched or unwatched), All/Lectures/Discussions, Unwatched only, Show hidden, Show all sections; multi-select with open, mark watched or unwatched, mark this and all older watched, hide, rename (sheet); keys: j and k move the selection, Return opens it, x toggles watched, g and G go to the top and bottom (`listKey`, which `KeyHelp.libraryEntries` lists); empty state with no followed course |
| `PlayerPlaceholderView.swift` | `PlayerWindowState` (the recording ID the player window shows, set by the library and the Next card), `PlayerUpNext`, and the player window: the recording's cached or freshly resolved playback info and its best transcript, titled and labelled with the transcript's state. While it shows a temporary transcript, it watches library updates and swaps in the final transcript in place (keeping the position), with a "Final transcript loaded" note at the top for 3 s. The window title keeps its opening text. It also remembers the course's layout and the recording's position, tinted with the course's colour, with a "‹ Library" button at the top left that closes the video and brings the library forward. In the last 30 s (or at the end) an `UpNextCard` shows "Next: <name>" with Play and a 10 s cancellable countdown that loads the next to watch into the same window. After loading, it attaches the lecture quiz through `AppModel.attachQuiz` (writing the questions first when needed, in the same task, so it stops when the window closes or changes recording). The Dev menu's test lecture still plays in a debug build, with `DevelopmentQuizGrader`'s sample questions |
| `OnboardingModel.swift` | `OnboardingStep` (step order, skipping sections), `OnboardingChoices`, `OnboardingModel` |
| `OnboardingView.swift` | The wizard, one step at a time |
| `SectionChoices.swift` | `SectionChoices`: discussion choices and labels such as `012 · Fri 12:30` |
| `OfferedSections.swift` | `OfferedSections`: the discussion section numbers offered per course, saved in UserDefaults, so a new-section prompt doesn't repeat |
| `PublishEvents.swift` | `PublishEvent` (succeeded or failed; the error's text is never kept) and `PublishEventSource`; the live source is `PipelinePublishEvents` |
| `SettingsView.swift` | General (Open at login, showing `SMAppService.mainApp`'s real status), Notifications (the new-recording switch), Lecture questions (Pause for questions, grading and question models and efforts, what's sent to Anthropic, Check Claude Code), Accounts, library folder and GitHub repository, follow toggles, each course's colour, discussion section, and slide folder |
| `DevelopmentMode.swift` | Debug only: `LECTERN_DEV_HOME`, the development environment |
| `DevelopmentSessionCheck.swift` | Debug only: the Dev menu (including **Open Test Lecture**) and the real-session check |
| `DevelopmentLecture.swift` | Debug only: reads the test lecture from the ignored `media/dev/lecture.json`; errors never carry the URL |
| `DevelopmentPlayerCheck.swift` | Debug only: `LECTERN_DEV_PLAYER_CHECK` plays the test lecture muted and writes timings to standard error (`soak` runs 10 minutes instead; `cache` plays at 3× while the whole file downloads and logs any waiting) |
| `DevelopmentStubs.swift` | Debug only: `StubUMichSession`, `StubGoogleDriveSession` |
| `SampleCatalog.swift` | Debug only: fake courses `FAKE 101` and `FAKE 202`, with fake recordings |

## Owns

- **App entry** and the phase: onboarding until one course is followed, then
  the library. Relaunch goes straight to the library because the followed
  courses are in the database.
- **Onboarding:** UMich sign-in → courses → discussion section per course
  (only when a course has more than one discussion) → Google sign-in and slide
  folders → Finish. Finish saves every discovered course, followed or not, and
  the settings of the followed ones, through one `LibraryStore` call. Nothing is
  saved before Finish, so quitting mid-onboarding starts it again.
- **Library window:** followed courses, the chosen course's recordings with
  standard names and a watch mark (blue dot unwatched, ring started, check
  watched). With one course on show, rows drop the course code; every row drops
  the `Untitled` placeholder (`LibraryListing.shortName`). Only a temporary or
  missing transcript is labelled; a final one has no label. The list is grouped
  by week (`LibraryListing.weekGroups`: This Week, Last Week, `Oct 18 – 24`).
  Each row shows its length (`1 h 18 min`), and a started one adds its time
  left at 1× (`· 39 min left`). When the course has a saved playback speed
  other than 1×, the started row adds the faster time (`· 39 min left · 20 at 2×`).
  Each sidebar course shows its unwatched count
  as a badge, and the sidebar loads every followed course so the counts are
  complete.
  Toolbar: List/Calendar, All/Lectures/Discussions, Play Next, and a View menu
  holding Unwatched Only, Show Hidden, Show All Sections, and Check Now (⌘R). Double-click or Open goes to the player window, replacing the recording
  it shows (a multi-selection opens the topmost). Play Next (⌘↩) opens the next to
  watch in the one course on show: the oldest in-progress recording, else the oldest
  unwatched (`LibraryListing.nextToWatch`). Mark as Watched or
  Unwatched, Hide, Show, and Rename are in the context menu. Rename saves the owner's name, which becomes the topic and moves the
  library file at the next publish; a blank name clears it.
- **Player window:** one window that plays the recording `PlayerWindowState` names.
  `AppModel.nextRecording(after:)` finds the next to watch in the same course for
  the Next card. It plays the saved transcript, or Leccap's
  raw captions when none is saved. The title says final, temporary, raw, or none.
  The app passes the transcript state to the player, and `PlayerMemory` keeps each
  course's layout and each recording's position in UserDefaults.
- **Lecture quiz:** with Pause for questions on, `AppModel.attachQuiz` attaches a
  `QuizSession` to a real recording's player: the saved quiz when it came from this
  transcript, or a new one written while the controls say "Writing questions…". It
  passes the lecture's slide text when a synced deck covers its number. A failure
  leaves "Questions unavailable: <reason>" (`ClaudeError`'s fixed text). Outcomes
  go to `QuizStore`'s log. A final transcript swapped in keeps the session; the next
  open rewrites the questions. Quizzes live in `Application Support/Lectern/quizzes`
  (a development run's in `<folder>/quizzes`). This is the app's only Claude call.
- **Import:** with a library folder set, Settings offers the import or Skip
  Import. Publishing waits for one of them, because the import refuses to
  write over existing files.
- **Settings:** open at login (`SMAppService.mainApp`, showing the system's
  status), the new-recording notification switch, lecture questions (on or off,
  grading and question models and efforts, Check Claude Code), sign-ins, the library folder
  and GitHub repository (checked, then saved in UserDefaults; no tokens), follow
  toggles, each course's discussion section and slide folder.
- **Notices:** after each library update, the followed recordings that are new
  or got a final transcript since the last snapshot post one notification each.
  The first snapshot after launch posts nothing. Permission is asked the first
  time one is sent. Nothing posts outside the app bundle.
- **Banners:** development run, failed action, a required tool missing (the
  launch check; LibreOffice never shows), failed publishing, a job that failed
  repeatedly (dismissed), a sign-in that expired while the app ran, UMich
  sign-in expired, Google sign-in needed, new discussion sections, and slide
  review (decks whose names need a check, files that didn't sync), one per
  followed course, kept in memory. Each has fixed text, never an error's text,
  token, URL, or cookie. While UMich's expired banner shows, the app watches
  for the owner to sign in to UMich in a browser (Brave) and clears the banner
  and resumes the work by itself when they do.
- **Library, no courses:** with no followed course, the library says to follow
  one in Settings.

## Doesn't own

Networking, parsing, storage, or transcript logic; those live in the other
targets. Views call into them through `AppModel`, `LibraryModel`, and
`OnboardingModel`. Section rules come from `SectionRules` and naming from
`RecordingNaming`. Storage is `LocalDatabase`, reached through `LibraryStore`.

## Development runs

`tools/run-dev.sh [folder]` builds a debug app and opens it with
`LECTERN_DEV_HOME` set to a folder. With no folder it makes a new unique
temporary folder and prints it. Passing that folder again relaunches on the
same database. The debug build then:

- keeps the database at `<folder>/lectern.sqlite`, never in Application
  Support (a `precondition` stops a folder inside it),
- uses stub sign-ins, which are signed in on a relaunch of an existing database,
- offers the fake `FAKE 101` and `FAKE 202` courses, and shows a banner
  saying so,
- checks the Mac's tools at launch, as a normal run does.

Release builds don't compile `Development*.swift` or `SampleCatalog.swift`.
Without the variable, the app uses the real library file, the real sessions,
and the background work.

## Checking the real session

In a debug build without `LECTERN_DEV_HOME`, **Dev > Check UMich Session** runs
discovery on the real session with an in-memory store that counts every course
as followed, saves nothing to the library, and reports course codes, recordings,
and whether `URLSession` with copied cookies gets through. Run
`LECTERN_DEV_SESSION_CHECK=1 build/Lectern.app/Contents/MacOS/Lectern` to do the
same at launch: it signs in only if needed, writes to standard error, and quits.

## Not done yet

- The owner's checks in the built app (IMPLEMENTATION_PLAN.md §12): play a
  lecture, sign-in expiry, a new recording, the temporary → final swap, and a
  publish.
- Captions overlay in the player: not built, and no card covers it yet.
- Hidden handling lives in `LibraryListing` (`!isHidden`). `SectionRules` has no
  hidden rule, and this target doesn't change `LecternCore`.

## Notes

- Built with `swift build`, then wrapped into `Lectern.app` by
  `tools/build-app.sh` (Info.plist, icon, bundle id).
- Tests are in `Tests/LecternAppTests`: banners, offered sections, publish state,
  renames, library settings, tool checks, background events, and the library's
  course list. The SwiftUI views are checked by hand.
- The player's shortcuts (space, arrows, 1/2/3 for panels) are in
  `LecternPlayer`'s `PlayerControls.swift`.
