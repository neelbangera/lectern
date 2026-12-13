# Orchestration guide and task cards

For an **orchestrator agent** that hands tasks to worker agents (for example
Haiku for narrow tasks, stronger models for hard ones), each in its own T3
Code worktree. Read [OVERVIEW.md](OVERVIEW.md) and
[IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md) first.

## Model tiers

| Tier | Model | Use for |
| --- | --- | --- |
| **H** | Haiku 5.5 (`claude-haiku-5-5`) | Pure functions with fixtures and an answer key; formatting; small scripts with a fixed interface |
| **S** | Sonnet 5.5 (`claude-sonnet-5-5`) | Multi-file work, ports needing judgment, storage, queues, subprocesses |
| **O** | Opus 5.5 (`claude-opus-5-5`) | Apple frameworks with unknowns (AVFoundation sync, WebKit sessions, OAuth), debugging without Xcode |

The orchestrator itself should be **S or O**, except for routine work (see
below). If an H task fails its "done when" check twice, reassign it to S
rather than retrying.

## Rules every worker gets (paste into each task)

1. Work only in the files and folders the card lists. Don't edit
   `Package.swift`, other targets, or shared fixtures unless the card says
   so. Ask the orchestrator if you need to.
2. Before finishing, run the card's check command (always at least
   `swift build` plus the listed tests). If it fails, fix it yourself, up to
   2 attempts, before reporting.
3. Update the README of every folder you changed if what it contains
   changed.
4. Never commit media, real recording URLs or keys, site keys, cookies,
   tokens, emails, or real transcript text. Fixtures are fake. Real captures
   in `~/Documents/lectern/media/` (git-ignored, absent from worktrees; use
   absolute paths) are for manual checks only.
5. No Claude, cloud, or network calls from code or scripts, except the ones
   the card names (Leccap, Canvas, S3, Google Drive, GitHub).
6. `~/Documents/lecture-transcripts` is read only.
7. Tests use Swift Testing (`import Testing`). XCTest isn't installed. Tests
   that read timestamps use the `America/Detroit` time zone.
8. Keep public APIs small and documented with a one-line doc comment. Match
   existing style.
9. Final report, with no logs: STATUS / CHANGED (files) / TESTS (pass and fail
   counts, failing test names) / ISSUES (up to 3 bullets, including anything
   unfinished or uncertain).

## Orchestrator rules

- **Plan:** use the task cards. Add a card only for work that has none.
- **Dispatch:** send the card ID and anything the card doesn't say. Never
  restate the card.
- **Reads:** read directly if you know the file and need under about 150
  lines. Delegate multi-file searches and ask for a summary of 10 lines or
  fewer with `file:line` references.
- **Parallel:** dispatch tasks in one turn only if they touch different
  folders. Otherwise sequence them.
- **Escalation:** continue the same worker for a small fix. After 2 failed
  attempts, reassign one tier up. Don't debug in the orchestrator.
- **Verify every task yourself,** with output trimmed to the last 20 lines:
  1. Run the card's check; don't rely on the worker's report.
  2. Compare `git diff --name-only` to the card's Touch list. Anything outside
     it fails.
  3. Open the full diff only for failures, changes to existing tests,
     `Package.swift`, migrations, or auth and token code.
- **S and O tasks:** have a fresh Sonnet reviewer check the diff against the
  card and return 5 findings or fewer.
- **Context:** finish each wave by updating the Status table, then start a
  fresh orchestrator from it. A fresh session has a real startup cost, so give
  each orchestrator at least 2 cards.
- **Target:** about 3 orchestrator turns per task (dispatch, verify, merge).
  Put the verify steps in one command. Keep messages brief, with no recaps.
- **Finish:** wait for every worker before ending your turn. A `claude -p` run
  stops background workers 10 minutes after its last turn.

## Routine work

A card is routine only if all of these are true:

- It's H tier.
- It stays within its Touch list.
- Its check is deterministic, using fixtures or an answer key.
- It doesn't touch `Package.swift`, migrations, auth and token code, or
  existing tests.

Routine work runs on Haiku 5.5:

- **Orchestrator:** Haiku 5.5 at `max`. It dispatches and verifies, but doesn't
  decide.
- **Workers:** every spawned worker is Haiku 5.5 at `xhigh`. Use the
  `routine-worker` agent (`.claude/agents/routine-worker.md`). A T3 worktree
  worker from `delegate_task` doesn't use that file, so set `claude-haiku-5-5`
  and effort `xhigh` in the call and paste the agent's instructions.
- **Escalation:** move to Sonnet on any failed check, merge conflict, change
  outside Touch, or need for a judgment call. Don't change Haiku's effort
  instead.
- **Model choice:** pick the orchestrator model when the wave starts. Caches
  are per model, so switching mid-thread loses the cached context.

### Staying under Haiku's 100K price line

A Haiku 5.5 request costs 5x more when its prompt is over 100,000 tokens. The
count includes cache reads and writes, and each request is priced on its own,
so a session stays on the higher rate for every turn until it compacts.

- **Effort:** don't run `routine-worker` at `max`. Its output refills the 100K
  window, so compaction loops and the worker fails. For `max`, use an agent
  with the default window and accept the higher rate.
- **Compaction:** `routine-worker` sets `autoCompactWindow: 100000`, which fires
  near 67K. For Haiku
  orchestrators and `delegate_task` workers, run `/autocompact 100k` once in a
  Haiku session; it's saved for that model only. Without this, Haiku compacts
  at about 967K.
- **One card per worker.** Never reuse a worker for a second card.
- **Trim output.** Keep build and test output to the last 20 lines, and read
  files by range rather than whole. Compaction can't undo one oversized result
  in time, because that request has already gone over.
- **Token estimates:** Haiku 5.5 counts the same text as about 30% more tokens
  than Haiku 4.5, so don't reuse old estimates.

## Cost benchmark (2026-11-02)

API list prices, with an Opus 5.5 orchestrator at `medium` and Haiku 5.5
workers at `xhigh`. The new-rule runs replayed past H cards from commit
`bb57205` in throwaway checkouts, so they're small cards compared with an
average over mixed ones.

| | Old rules (21 cards) | New rules, 1 card | New rules, batched |
| --- | ---: | ---: | ---: |
| Opus cost per card | $0.39 | $0.53 | $0.26 |
| Opus requests per card | 5 | 8 | 5.3 |
| Largest Opus prompt | 218K | 51K | 67K |
| Haiku cost per card | about $0.36 | $0.04 | about $0.08 |
| Haiku requests over 100K | 377 of 610 | 0 | 0 of 67 |

- **Batched run:** 3 cards committed (T-02, T-06, T-12). T-13 was dispatched,
  but `claude -p` stopped its worker, so its cost isn't complete.
- **What helped:** batching 3 to 5 cards per Opus session, and keeping sessions
  small. Requests per card barely changed.
- **Not tested:** cheaper orchestrators haven't been measured.
- **Later T-24 runs:** with `autoCompactWindow: 100000`, compaction fired near
  67K. Haiku at `max` wrote 497K tokens in 64 requests, hit 30 compactions, and
  failed. The same model at `max` with the default window finished parts of
  similar size.
- **Rerun:** `media/cost_report.py` is a local, ignored script that reads
  session logs and makes no model calls.

## Practical notes for the orchestrator

- **Build time:** the first `swift build` in a fresh worktree compiles GRDB
  (about 8 minutes on this Mac). Workers on targets that don't need
  `LecternLibrary` can iterate with `swift build --target <Target>`, but must
  run the full `swift build && swift test` once before reporting.
- **Merging:** merge one task at a time into `main`; rebuild and run `swift
  test` on `main` after each merge. Resolve `Package.swift` changes yourself.
- **Parallel safety:** tasks in the same wave touch different folders. Two
  tasks that both need a new file in `LecternCore/Models/` should be
  sequenced, not parallel.
- **Owner time:** the owner prefers short, plain updates and dislikes long
  waits and wasted usage. Don't poll; don't run long jobs without a reason;
  ask before anything that costs money or uploads data.

## Status

| Done | Item |
| --- | --- |
| ✅ | **T-00 M0 skeleton:** `Package.swift` (8 targets, 5 test targets, GRDB 7), placeholder sources, smoke tests, `tools/build-app.sh` |
| ✅ | **T-01 fixtures (part 1):** Canvas, two site pages with naming answer keys, product API (ready and pending), Okta expiry page. See `Tests/Fixtures/README.md` |
| ✅ | **T-02 core models** |
| ✅ | **T-03 Leccap and Canvas parsing:** tested on fake fixtures only; the raw type is `SiteRecording`, which T-17 maps to `LecternCore.RawRecording`. Confirm Okta detection on real responses in T-16 |
| ✅ | **T-04 naming rules:** no short-duration junk rule, because inputs have no duration and the plan gives no threshold |
| ✅ | **T-05 section rules** |
| ✅ | **T-06 deck names:** names with spaces (`Lec 06 RA.pdf`) aren't recognized; a leading `005` without `lec` reads as a discussion, so T-21 must check Drive names; T-12 titles can be nil |
| ✅ | **T-12 slide text** |
| ✅ | **T-13 library files:** single line breaks render as one paragraph on GitHub; revisit in T-22 |
| ✅ | **T-18 parakeet helper** |
| ✅ | **T-07 cleanup fixture:** the Python tool keeps the stutter `I- I think`, so the Swift port does too |
| ✅ | **T-08 repeat filter:** ports a Python quirk on purpose: one word repeated 9–11 times isn't cut to one copy |
| ✅ | **T-09 vocabulary check:** bundles `en-zipf.tsv` (1.26 MB, CC BY-SA 4.0, attribution in `Resources/README.md`). Non-Latin scripts and emoji aren't ported from wordfreq |
| ✅ | **T-10 vocabulary builder** |
| ✅ | **T-14 local database:** `upsertCourse` writes `isFollowed`, so T-17 must pass the current value |
| ✅ | **T-15 job queue:** nothing calls `tick` or `runDue` yet. `lastError` stores error text as is, so job bodies must never throw errors containing tokens or URLs |
| ✅ | **T-19 audio:** HTTP download not yet run on a real URL (T-25); 32 kbps gives 21.3 MB on the benchmark lecture. That lecture's Parakeet output has a 231 s stretch with no words and none in the last 228 s; silence or dropped speech isn't known |
| ✅ | **T-20a setup steps:** `docs/SETUP.md`; the owner followed them, and the client works. Whether the console names matched wasn't checked |
| ⏳ | **T-20 Google sign-in:** in the built app on 2026-11-02, the owner signed in, a relaunch kept the sign-in, and `LECTERN_DEV_DRIVE_CHECK=301` listed `Public DEMO 301 F26`; its `Lecture` subfolder has 13 decks. Only the 7-day check is open: Google stated a refresh lifetime of 167 hours, but no real expiry has happened. Rerun the check on or after 2026-11-09 and record the result. A real download or export hasn't run (T-21 does), and those paths are tested with fakes. Expiry reaches the app only as `GoogleError.signInNeeded`; T-25 has to turn it into the banner. Lectern never deletes tokens on its own, only on the owner's sign-out. The owner hasn't published the app yet; the steps are in `SETUP.md`, and publishing is what should lift the 7-day limit. The picker lists every folder in the account. The slide folder is the `Lecture` subfolder, not the course folder. Shortcuts in a folder count as unsupported files |
| ⏳ | **T-23 migration:** planning and a tested write step are done, and the dry run covers 88 items. Not run on real data. The owner chooses in the app, not in chat or config (see the card). The caller must pass the `LecternSlides` extractor. Topics come from slide file names, so they're provisional. Section discussions match recordings by date, but the app caller must pass `recordings`; without them every section discussion shows as unmatched |
| ✅ | **T-16 UMich session:** in the built app after sign-in, discovery listed DEMO 301 (26 recordings) and DEMO 402 (63), and a relaunch kept the session with no window. Login cookies are session-only, so they're kept in the Keychain, a decision made during this card. `URLSession` with copied cookies passed (see `LECCAP_NOTES.md`). The check ran through `LECTERN_DEV_SESSION_CHECK`; the Dev menu item itself isn't confirmed to have run. Not run for real: the fallback for an expired Leccap session. A Canvas 401 reports expiry; a tool launch ending on a Canvas sign-in page doesn't |
| ⏳ | **T-17 discovery:** first contact ran on the real session through T-16's check, with names read in part; `/leccap/site/<sitekey>` through the WebView, full name checking, and real 429 or 503 handling haven't run. T-25 adds the `LocalDatabase` adapter. Backoff and paging past one page are tested with fakes only. `Retry-After` is read from the real fetcher's headers (T-27, T-32). Deck topics, and recording length aren't done |
| ⏳ | **T-21 slide sync:** tested with fakes only; the real DEMO 301 sync can run now that T-20 lists the folder; pick its `Lecture` subfolder. T-25 adds the store adapter and triggers vocabulary refresh and topic fill-in from `changedDecks`. Real `soffice` not run. A renamed deck's old `.pdf` and `.md` are removed after the new records save; a failed delete is silent. Run one sync per course at a time (one job per kind covers this) |
| ⏳ | **T-24 app shell:** works with stubs through `tools/run-dev.sh`, checked by a harness that wasn't committed; nobody has confirmed the window by eye. The real library runs through T-25's wiring; the owner's check by eye is open. New-section and publishing-failure banners, library settings, renaming, and `LecternAppTests` are in, tested without a window, and not checked by eye. Settings use UserDefaults, and nothing reads them yet |
| ✅ | **T-26 polish:** `ToolCheck` runs at launch for `ffmpeg`, `uv`, `git`, and LibreOffice. Session-expired, missing-tool, and failed-job banners and the empty library state are in; `tools/run-dev.sh` still can't show them. The rest moved to T-29 (layout memory) and T-31 (documentation), both done |
| ⏳ | **T-11 player:** built in `PlayerPlaceholderView` on T-02's models; plays the real lecture from S3 in the debug app, through **Dev > Open Test Lecture**. Waits for the owner's check by eye of dividers, shortcuts, clicks, and sound; the list is in `PLAYER_NOTES.md`, with measurements. Real playback data waits for T-25; until then a debug build plays the test lecture for any recording. Outside the Touch list: `parseProduct` now reads Leccap's string numbers and strips `<br />`, and the player's tests are in `LecternAppTests`, since `LecternPlayer` has no test target. Open: `AVPlayer` reads ahead about 470 MB, and `preferredForwardBufferDuration` doesn't limit it; playback stopped by itself in 3 of 7 runs, probably from headphone commands (unproven). Captions overlay isn't built. The temporary or final label is in (T-30) |
| ⏳ | **T-25 wiring:** code done and tested with fakes (2026-11-03): `Sources/LecternApp/Pipeline/` runs discover → resolve → fetch audio → temporary transcript → caption check → final transcript → publish, and slide sync on a schedule, on the database queue. The catalog, the `LocalDatabase` and slide-store adapters, the service and publish events, the player on real recordings, the import from Settings, and the fixed banner text (`UserMessage`) are in the app. Decision: an expiry doesn't sign out; it pauses that service's jobs without using attempts until the owner signs in again. Publishing waits until the library folder is set and the import is run or skipped. Not run for real: the §12 checklist (play, expiry, new recording, temporary → final swap, publish) needs the owner. The renames, slide review, and `context/` gaps were closed by T-28 |
| ✅ | **T-22 publishing:** real GitHub push untested. No pull or rebase (single writer), no file removal, retries stop after about 45 minutes, no Keychain token fallback, and a local failure drops its batch |
| ✅ | **T-27 Retry-After:** discovery waits for `Retry-After` on 429 and 503, as seconds or an IMF-fixdate, capped at 8 s; a missing or unreadable value uses the computed wait. T-32 fills the headers from the real fetcher |
| ✅ | **T-28 library gaps:** a rename becomes the topic and moves the library file with `git mv`. The pipeline checks the renames table each cycle (about 30 s) and publishes after the 60 s debounce. Slide review (`needsReview`, file issues) shows as an in-memory banner per followed course. `context/glossary.txt` and `corrections.tsv` publish; `names.txt` and `lectures/` don't. Not run on a real library |
| ✅ | **T-29 layout memory:** `PlayerMemory` saves each course's panel layout and each recording's position in UserDefaults. A saved layout beats Leccap's whiteboard default. The layout is written on every change, with no throttle. The app passes `transcriptState` to the player |
| ✅ | **T-30 player data gaps:** `PlaybackInfo.showWhiteboard` is read from Leccap's `info.showWhiteboard`, and the whiteboard starts hidden when it's false. A cache row written before the key reads as shown. The "Temporary" or "Final" label is in. Debug-only log of `AVPlayer`'s rate-change reason, not yet checked against a real stop (manual check 8) |
| ✅ | **T-31 documentation:** folder READMEs, `OVERVIEW.md`, the IMPLEMENTATION_PLAN milestones, `HANDOFF.md`, and the player and Leccap notes now match the code. Not committed when written |
| ✅ | **T-32 headers from the real fetcher:** `fetch` results carry response headers into `FetchedResponse`; a tool launch and the Okta page fallback return none and use the computed wait. A real 429 or 503 is manual check 5 |
| ✅ | **T-33 to T-45 usability (2026-11-05):** all built by Haiku workers and merged; 528 tests pass. None checked by eye in the running app. Known gaps: T-44 `/` isn't bound because the library has no filter field, and j/k don't work in the calendar view; T-45's faster time is bare minutes (`75 at 2×`) over an hour; T-41 keeps the window title's "temporary transcript" after a swap; T-43's `pip` symbol, size, and position are unchecked; T-39 makes headphone commands reach Lectern on purpose (see manual check 8); T-38 multi-select Open now opens only the top recording |
| ✅ | **T-46 lecture quiz (2026-12-01):** built on three branches (`quiz/core`, `quiz/player`, `quiz/app`) and tested with fakes only; 603 tests pass. Nobody has seen the card on screen, and no real lecture has had questions written yet; the owner's checks are in HANDOFF.md, "Lecture quiz" |

## Dependency waves

```text
Wave 1 (parallel):  T-02 models  ·  T-06 deck names  ·  T-07 cleanup fixture  ·  T-11 player prototype
                    T-12 slide text  ·  T-18 parakeet helper  ·  T-20a Google Cloud setup (owner)
Wave 2 (parallel):  T-03 parsing  ·  T-04 naming  ·  T-08 repeat filter  ·  T-13 library files  ·  T-14 database
Wave 3:             T-05 sections  ·  T-09 vocab check  ·  T-10 vocab builder  ·  T-15 job queue  ·  T-19 audio
Wave 4:             T-16 UMich session  →  T-17 discovery  ·  T-20 Google sign-in  →  T-21 slide sync
Wave 5:             T-22 publish  ·  T-23 migration  ·  T-24 app shell and onboarding
Wave 6:             T-25 end to end wiring  ·  T-26 polish
```

---

## Task cards

Each card: **tier**, **depends on**, **touch** (files allowed), **do**,
**done when**.

### T-02 Core models · H · depends: none
- **Touch:** `Sources/LecternCore/Models/` (new), `Tests/LecternCoreTests/`.
- **Do:** Define `Codable`, `Sendable`, `Hashable` value types from
  IMPLEMENTATION_PLAN.md §3: `Course`, `Recording` (+ `RecordingKind`
  lecture/discussion, `TranscriptState` none/temporary/final),
  `DiscussionChoice` (all, none, section(String)), `Rect` (x, y, w, h in
  pixels plus `normalized(in:)`), `PlaybackInfo` (mp4URL, frameSize,
  videoRect?, slidesRect?, slideTimes [(n, seconds)], whiteboard
  [(file, seconds)] + folder URL, captions), `TranscriptSegment` (start,
  end?, text, source leccap/parakeet), `SlideDeck`. No parsing logic here.
- **Done when:** `swift build && swift test --filter LecternCoreTests`
  passes with round-trip encode/decode tests for each type.

### T-03 Leccap and Canvas parsing · H · depends: T-02
- **Touch:** `Sources/LecternLeccap/Parsing/`, `Tests/LecternLeccapTests/`.
- **Do:** Pure functions:
  - `parseCanvasCourses(_ data: Data) -> [CanvasCourse]` (strip
    `while(1);`, keep code, id, term name trimmed),
  - `findRecordingsTool(tabsData:) -> URL path?` (label "Lecture
    Recordings", any tool id),
  - `parseSitePage(html:) -> (title: String, recordings: [RawRecording])`
    (extract `var recordings = [...]`, handle `\/` escapes),
  - `parseProduct(_ data: Data) -> PlaybackInfo` (MP4 URL = `https:` +
    mediaPrefix + sitekey + "/" + movie_exported_name + ".mp4"; rects from
    `movie_exported_*` only when `_present` is 1; whiteboard from the
    `writing-surface` aux source; captions),
  - `isSessionExpired(responseBody:finalURL:) -> Bool` (Okta page or
    redirect host contains `okta`).
- **Done when:** tests over every file in `Tests/Fixtures/` pass (add fixtures
  to the test target's resources by asking the orchestrator to edit
  `Package.swift`, or read them via `#filePath`-relative paths).

### T-04 Naming rules · H · depends: T-02
- **Touch:** `Sources/LecternCore/Naming/`, `Tests/LecternCoreTests/`.
- **Do:** Implement IMPLEMENTATION_PLAN.md §3 rules 1–6 as pure functions
  over a course's raw recordings: kind and section from `fileUnder` (both
  formats), junk, numbering, topic (title → deck topic → "Untitled"),
  instructor, display name, subtitle, library id, rename override. Inputs:
  course code and term, raw recordings (id, title, timestamp, fileUnder),
  optional `[lectureNumber: topic]` from decks, optional renames.
- **Done when:** output for `site-page-101.html` and `site-page-202.html`
  exactly matches `site-page-101.expected.json` and
  `site-page-202.expected.json`, plus a test that a deck topic replaces
  "Untitled" and a rename overrides the display name. (Tests may decode the
  site page JSON with a small helper rather than waiting for T-03.)

### T-05 Section rules and prompt data · H · depends: T-04
- **Touch:** `Sources/LecternCore/Sections/`, `Tests/LecternCoreTests/`.
- **Do:** From a course's recordings: list sections with kind and usual
  weekday(s) and time (mode of local start times), `needsSectionChoice`
  (more than one discussion section), and a filter: given a
  `DiscussionChoice`, which recordings are visible, processed, and
  published (lectures always; junk never; discussions only for the chosen
  section, all, or none). Also detect "new section appeared" given a
  previously offered list.
- **Done when:** matches the `course.sections` and `needsSectionChoice`
  blocks in both expected files, and filter tests pass for all/none/section.

### T-06 Slide deck name mapping · H · depends: none
- **Touch:** `Sources/LecternCore/Slides/`, `Tests/LecternCoreTests/`.
- **Do:** Parse instructor file names into lecture ranges and a standard file
  stem. Real examples: `lec01-intro.pdf` → 1, `01-intro`;
  `lec02-lec03_ER.pdf` → 2–3; `lec04-reln.pdf` → 4;
  `lec05-ER2reln.pdf` → 5; `lec06-RA.pdf` → 6; `lec07-lec8-SQL.pdf` → 7–8,
  `07-08-…`. Discussion decks like `01-er-diagrams-p1-intro.pdf`,
  `05.5-midterm-review.pdf`. Non-lecture decks (`midterm-review.pdf`) map to
  no lecture. The topic for the stem comes from a supplied deck title (first
  slide's text, from T-12) when the file name is an abbreviation; slugify it
  (`Relational Algebra` → `relational-algebra`).
- **Done when:** table-driven tests for all examples above pass.

### T-07 Cleanup fixture and reference output · S · depends: none
- **Touch:** `Tests/Fixtures/` (new files only), `transcription/` (only to
  add input/output path flags if needed; keep default behavior).
- **Do:** Write a short **made-up** Leccap-style transcript
  `leccap-transcript.md` (`[mm:ss] text` lines, about 80 lines) that
  includes: a 3+ word loop repeated 4+ times, a 1-word loop ("Okay.") 6+
  times, a real stutter, misheard course terms for a fake glossary
  ("MangoDB", a misspelled fake instructor name), and normal repetition that
  must survive. Add `glossary.txt`, `names.txt`, `corrections.tsv` for the
  fake course. Run the Python reference (`transcription/fix_transcript.py`)
  on it and save `leccap-transcript.cleaned.md` and
  `leccap-transcript.changes.txt`.
- **Done when:** the files exist, contain no real data, and the README in
  `Tests/Fixtures` lists them with the exact command used.

### T-08 Repeat filter in Swift · H · depends: T-02, T-07
- **Touch:** `Sources/LecternTranscripts/Cleanup/RepeatFilter.swift`,
  `Tests/LecternTranscriptsTests/`.
- **Do:** Port the repeat filter from `transcription/fix_transcript.py`
  exactly (3+ word phrase repeated 3+ times in a row, or 1–2 words 5+ times →
  one copy), on `[TranscriptSegment]`, returning segments plus change
  records.
- **Done when:** on the T-07 fixture, the loop removals match the Python
  `.changes.txt` entries of that kind, and unit tests cover edge cases
  (normal repetition kept).

### T-09 Vocabulary check and corrections in Swift · S · depends: T-08
- **Touch:** `Sources/LecternTranscripts/Cleanup/`,
  `Sources/LecternTranscripts/Resources/` (new), `Tests/LecternTranscriptsTests/`.
- **Do:** Port the vocabulary check (fuzzy matching against glossary and
  names, with the same guards) and `corrections.tsv` handling. Python uses
  `rapidfuzz` and `wordfreq`. Implement the needed fuzzy ratio in Swift and
  ship a word-frequency list as a bundled resource (export from `wordfreq`
  with a one-off script in `tools/`; ask the orchestrator to add the
  resource to `Package.swift`).
- **Done when:** full Swift cleanup of the T-07 fixture produces exactly
  `leccap-transcript.cleaned.md` and the same change list.

### T-10 Vocabulary builder in Swift · S · depends: T-12
- **Touch:** `Sources/LecternTranscripts/Vocabulary/`, tests.
- **Do:** Port `transcription/context.py`: rank distinctive terms, acronyms,
  and names from slide text (Markdown from T-12) into `glossary.txt`,
  per-lecture lists, `names.txt`; create `corrections.tsv` only if missing.
- **Done when:** on generated slide-text fixtures, output matches the Python
  script's output for the same input (add those fixtures).

### T-11 Player prototype (M1) · O · depends: none
- **Touch:** `Sources/LecternPlayer/`, `Sources/LecternApp/` (a temporary
  dev window), `docs/PLAYER_NOTES.md` (new).
- **Do:** Everything in [PLAYER_PROTOTYPE.md](PLAYER_PROTOTYPE.md). Use
  `Tests/Fixtures/product.json` shapes; for real playback read the local
  dev config and saved response under `~/Documents/lectern/media/`. Define
  any temporary model types locally in `LecternPlayer`, then switch to
  T-02's types after it merges.
- **Done when:** the brief's "done when" list, demonstrated with
  `tools/build-app.sh debug && open build/Lectern.app`.
- **Connect to:** `PlayerPlaceholderView` (`Sources/LecternApp/`) is where the
  player goes. T-02's models now exist, so use them instead of temporary types.
  T-26's per-course layout memory waits on this card.

### T-12 Slide text extraction · H · depends: none
- **Touch:** `Sources/LecternSlides/TextExtraction/`,
  `Tests/LecternSlidesTests/`, `Tests/Fixtures/slides/` (new).
- **Do:** PDFKit: PDF → Markdown with `## Slide N` per page, trimmed
  whitespace, empty pages kept as empty sections; also return the first
  slide's title line (for T-06). Generate 2–3 tiny fake PDFs for fixtures
  (for example with a script in `tools/` using PDFKit or `cupsfilter`).
- **Done when:** extraction tests on the fixture PDFs pass.

### T-13 Library file generation · H · depends: T-02
- **Touch:** `Sources/LecternLibrary/Files/`, `Tests/LecternLibraryTests/`.
- **Do:** Pure functions producing text: lecture and discussion Markdown
  (YAML front matter exactly as in [COURSE_REPO.md](COURSE_REPO.md), then
  `# title`, `## Transcript`, `[mm:ss]` or `[h:mm:ss]` lines), course
  `README.md` index (table of lectures and discussions with date, topic,
  links), root `README.md`, and relative paths
  (`fall-2026/demo301/lectures/05-mapping-er-to-relational.md`). Slugs:
  lowercase, ASCII, hyphens.
- **Done when:** golden-file tests (expected outputs written by hand in the
  test target) pass.

### T-14 Local database · S · depends: T-02
- **Touch:** `Sources/LecternLibrary/Database/`, `Tests/LecternLibraryTests/`.
- **Do:** GRDB `DatabaseQueue` at a given path (tests use in-memory),
  migrations for courses, recordings, playback cache (JSON blob), settings
  (discussion choice, slide folder per course), renames, jobs (for T-15).
  Small repository APIs: upsert recordings, list by course, update
  transcript state, get/set settings.
- **Done when:** migration and CRUD tests pass; reopening a file database
  keeps data.

### T-15 Job queue and scheduler · S · depends: T-14
- **Touch:** `Sources/LecternWorker/`, tests (add a `LecternWorkerTests`
  target via the orchestrator).
- **Do:** Durable jobs (kind, key, state, attempts, next run, last error),
  dedupe by (kind, key), exponential backoff, a runner with concurrency 1
  per kind and an injectable executor; a scheduler that enqueues periodic
  jobs. No real job bodies yet. Model it on the extension's Go queue
  (`../lecture-transcripts-extension/uploader/internal/queue/`).
- **Done when:** tests for enqueue/dedupe/retry/backoff/restart recovery
  pass with a fake clock.

### T-16 UMich session (WebKit) · O · depends: T-03
- **Touch:** `Sources/LecternLeccap/Session/`, a dev menu item in
  `Sources/LecternApp/`.
- **Do:** Persistent `WKWebsiteDataStore(forIdentifier:)`; a sign-in view
  that opens Canvas and reports success when `/api/v1/users/self` returns
  200; a hidden worker `WKWebView` that runs `fetch` via
  `callAsyncJavaScript` on Canvas or Leccap origins and returns body and
  final URL; expiry detection with T-03's `isSessionExpired`. Requires the
  owner to sign in once (UMich and Duo) when testing.
- **Done when:** in the built app, after sign-in, a dev action prints the
  owner's current course codes and the number of recordings in one Leccap
  course, and relaunching keeps the session. Record in
  `docs/LECCAP_NOTES.md` whether plain `URLSession` with copied cookies
  passes Cloudflare.
- **Connect to:** implement `LeccapSessionFetcher` (`Sources/LecternLeccap/Discovery/`) and
  set `FetchedResponse.statusCode` from the real response; if it stays at the
  default 200, T-17's backoff never runs. Replace `UnavailableUMichSession` by
  implementing `UMichSession` (`Sources/LecternApp/SignInServices.swift`). The
  sign-in window opens in the app, and the owner uses their own login.

### T-17 Discovery · S · depends: T-16, T-04, T-05, T-14
- **Touch:** `Sources/LecternLeccap/Discovery/`, tests with fakes.
- **Do:** Canvas courses → courses with the recordings tool → first contact
  (open the tool page so Canvas signs the LTI launch; read recordings; one
  product call for `sitekey`) → periodic site page fetch → upsert recordings
  with names and section rules → return new recordings. One request at a
  time, polite delays, never call `statsURL`.
- **Done when:** unit tests with a fake fetcher pass, and a manual run lists
  real DEMO 301 and 402 recordings with correct names.

### T-18 Parakeet helper · H · depends: none
- **Touch:** `tools/parakeet/`.
- **Do:** `transcribe.py` as specified in `tools/parakeet/README.md` (inline
  `uv` dependencies, model `mlx-community/parakeet-tdt-0.6b-v2`, JSON
  segments with word timestamps). Start from
  `~/Documents/lectern/media/benchmark/eng_parakeet.py`.
- **Done when:** `uv run tools/parakeet/transcribe.py
  ~/Documents/lectern/media/benchmark/audio.m4a /tmp/out.json` finishes in
  under 5 minutes and the JSON validates against the README's shape. Don't
  commit the output.

### T-19 Audio fetch and compression · S · depends: T-15
- **Touch:** `Sources/LecternTranscripts/Audio/` (or `LecternWorker` jobs as
  the orchestrator decides).
- **Do:** Download only the audio track from the S3 MP4 (`ffmpeg -vn -c:a
  copy` over HTTP), then compress to speech quality (mono, low bitrate, for
  example AAC 32 kbps or Opus), with timeouts and a check for missing
  `ffmpeg`. Then run the Parakeet helper (T-18) and parse its JSON into
  segments.
- **Done when:** a manual run on the real lecture produces a compressed file
  of about 15–20 MB and a temporary transcript.

### T-20a Google Cloud project · owner, with an S agent writing steps
- **Do:** Write `docs/SETUP.md` with exact steps: create project, enable
  Drive API, OAuth consent (internal or external testing), create client
  (desktop or iOS/macOS type), choose scope. The owner follows them and
  stores the client id in an ignored local config.

### T-20 Google sign-in and Drive client · O · depends: T-20a
- **Touch:** `Sources/LecternSlides/Google/`.
- **Do:** OAuth 2.0 with PKCE (`ASWebAuthenticationSession` with a custom
  scheme registered in `tools/build-app.sh`'s Info.plist, or a loopback
  redirect), token refresh, Keychain storage, minimal Drive client
  (`files.list` by folder, `files.get` metadata, download, export Google
  Slides to PDF).
- **Done when:** in the built app, the owner signs in and a dev action lists
  the DEMO 301 slide folder. Record whether Google forces re-sign-in after 7
  days.
- **Connect to:** read the client ID from the ignored config in
  [SETUP.md](SETUP.md). Replace `UnavailableGoogleDriveSession` by implementing
  `GoogleDriveSession` (`Sources/LecternApp/SignInServices.swift`), and conform
  the Drive client to the protocol T-21's fake uses in
  `Sources/LecternSlides/Sync/`.

### T-21 Slide sync · S · depends: T-20, T-06, T-12, T-14
- **Touch:** `Sources/LecternSlides/Sync/`.
- **Do:** Per course folder, diff by file id and `modifiedTime`, download
  new or changed files, convert `.pptx` with LibreOffice if present (else
  report), extract text (T-12), map names (T-06), store deck records,
  trigger vocabulary refresh and topic fill-in.
- **Done when:** unit tests with a fake Drive client pass, and a manual sync
  of DEMO 301 produces the same decks as `~/Documents/lecture-transcripts`.

### T-22 Publishing to lectern-library · S · depends: T-13
- **Touch:** `Sources/LecternLibrary/Publishing/`.
- **Do:** Write generated files into a checkout path, `git add`, commit with
  a clear message, `git push`, via `/usr/bin/git` subprocesses; batch and
  debounce; retry when offline; `git mv` on renames; never publish temporary
  transcripts or hidden sections.
- **Done when:** tests against a temporary local bare repository pass
  (commit and push happen, file layout correct).

### T-23 Migration from lecture-transcripts · S · depends: T-04, T-06, T-12, T-13, T-22
- **Touch:** `Sources/LecternLibrary/Migration/` (and a dev action).
- **Do:** Read `~/Documents/lecture-transcripts` (read only), merge plain and
  timestamped transcripts into one file per lecture with front matter, map
  slides and extract text, discussions only for the chosen section, generate
  indexes, write into `~/Documents/lectern-library`. Show a dry-run summary
  before writing; push only after the owner approves.
- **In the app:** migration runs from the app after onboarding, not as a dev
  action. It uses the discussion choice from onboarding (T-24), shows the
  dry-run summary for review, and writes and pushes only when the owner
  approves there. The old repo records no sections, so a single-section choice
  must match old discussions to Leccap recordings by date (needs T-16 and
  T-17); anything unmatched is shown, never dropped.
- **Done when:** the dry run lists every DEMO 301 and 402 item with its new
  path, and after approval in the app `lectern-library` on GitHub shows both
  courses.

### T-24 App shell and onboarding · S · depends: T-05, T-14, T-16
- **Touch:** `Sources/LecternApp/`.
- **Do:** Library window (courses sidebar, recordings list with standard
  names and transcript state, "Show hidden", "Show all sections"),
  onboarding (UMich sign-in → courses → discussion section per course →
  Google sign-in and folders), Settings, banners. Player window hosts T-11.
- **Done when:** a fresh launch walks through onboarding and shows the real
  library; relaunch skips onboarding.

### T-25 End-to-end wiring · O · depends: T-15, T-17, T-19, T-21, T-22, T-24
- **Do:** Connect real job bodies: discover → resolve → fetch audio →
  temporary transcript → check captions → final transcript (cleanup) →
  publish; slide sync on schedule. Verify the temporary → final swap on a
  fresh lecture.
- **Also connect:**
  - `PublishEventSource` and `ServiceEventSource`, which only have stubs.
  - The `LocalDatabase` and T-21 store adapters, and the settings from T-24.
  - The `recordings` argument of `LibraryMigration.plan`.
  - Decide whether a session expiry also signs the service out.
  - Stop the `.failure` banner showing raw error text.
- **Done when:** the manual checklist in IMPLEMENTATION_PLAN.md §12 passes.

### T-26 Polish · S · depends: T-25
- Error states, layout memory per course, launch checks for `ffmpeg`, `uv`,
  `git`, and LibreOffice, and documentation updates.
- What's left of it moved to T-29 (layout memory) and T-31 (documentation).

## Finishing cards (added 2026-11-03)

The build cards are done. These are the coding work left, from the status rows
above and `PLAYER_NOTES.md`. Real-service and by-eye checks aren't cards; they
are listed under [Manual checks](#manual-checks), and a bug found there becomes
a new card. T-27, T-28, and T-30 only need fakes and can run in parallel;
T-27 and T-30 fit `routine-worker`. T-27 to T-32 are done; T-32 came out of
T-27's gap.

### T-27 Read `Retry-After` · H · depends: none
- **Touch:** `Sources/LecternLeccap/Discovery/`, `Tests/LecternLeccapTests/`.
- **Do:** On a 429 or 503, wait for the `Retry-After` header (seconds or an
  HTTP date) when present, capped at the longest backoff, instead of the
  computed delay. `FetchedResponse` may need a headers field; set it in
  `LeccapSessionFetcher` too.
- **Done when:** fake-fetcher tests cover seconds, a date, a missing header,
  and a value over the cap.

### T-28 Library gaps from T-25 · S · depends: none
- **Touch:** `Sources/LecternApp/Pipeline/`, `Sources/LecternLibrary/`,
  `Sources/LecternApp/` (banner only), tests.
- **Do:** A rename moves the recording's library file with `git mv` through
  `LibraryPublisher`. Slide sync's `needsReview` and file issues show as a
  banner or a list in the course view. Publish the course's `context/`
  vocabulary as COURSE_REPO.md describes.
- **Done when:** tests against a temporary bare repository show a rename
  moving the file and `context/` published, and an app test shows the
  `needsReview` state.

### T-29 Layout memory per course · S · depends: none
- **Touch:** `Sources/LecternPlayer/`, `Sources/LecternApp/`, tests.
- **Do:** Save which panels are shown, which is large, and the divider
  positions per course, and restore them when a recording from that course
  opens. Also remember the playback position per recording.
- **Done when:** app tests cover save and restore across a new model
  instance.

### T-30 Player data gaps · H · depends: none
- **Touch:** `Sources/LecternCore/Models/`, `Sources/LecternLeccap/Parsing/`,
  `Sources/LecternPlayer/`, their tests.
- **Do:** Carry Leccap's `info.showWhiteboard` in `PlaybackInfo` and hide the
  whiteboard panel by default when it's false. Show a "Temporary" or "Final"
  label for the transcript. Log `AVPlayer.rateDidChangeNotification`'s reason
  in debug builds, to find the stops in `PLAYER_NOTES.md`.
- **Done when:** parsing tests read `showWhiteboard` from the fixtures, and
  the player builds with the label.

### T-31 Documentation · S · depends: T-27 to T-30
- **Do:** Bring every folder README, `OVERVIEW.md`, `IMPLEMENTATION_PLAN.md`
  milestones, and `HANDOFF.md` up to date with the finished code. Remove
  dev-only steps the owner no longer needs.
- **Done when:** each README matches its folder, and no doc names a stub or
  card as pending that is done.

### T-32 Headers from the real fetcher · H · depends: none
- **Touch:** `Sources/LecternLeccap/Session/`, `Tests/LecternLeccapTests/`.
- **Do:** Fill `FetchedResponse.headers` in `LeccapWebFetcher`. The WebView's
  `fetch` result carries the status and final URL today, not the headers, so
  add them there and map them in the pure step that builds `FetchedResponse`.
  Discovery already matches `Retry-After` case-insensitively. Don't log headers.
- **Done when:** a test of that mapping shows headers passing through, and a
  429 with `Retry-After` in the fake path waits the header's time. The real 429
  or 503 is the owner's check (manual check 5).

## Usability cards (added 2026-11-05)

From [UI_BACKLOG.md](UI_BACKLOG.md); each card names its backlog items. The
owner asked for Haiku workers on all of them. Tests go in
`Tests/LecternAppTests/` as **new** files (don't edit existing tests). Every
card also allows the README of each folder it touches. View-only changes
can't be checked by a test, so keep the logic in small testable functions
and the views thin. Workers run `swift build --build-tests` then
`swift test --skip-build`.

```text
Wave A (parallel):  T-33 speed  ·  T-34 transcript search  ·  T-35 library rows  ·  T-36 notifications
Wave B (parallel):  T-37 volume and focus  ·  T-38 play next, reuse window
Wave C (parallel):  T-39 media keys  ·  T-40 Playback menu and key help
Wave D (parallel):  T-41 transcript swap  ·  T-42 skip to start  ·  T-43 mini player
Wave E:             T-44 vim keys  ·  T-45 time left at speed
```

### T-33 Speeds, speed keys, remembered speed · H · U-3, U-12
- **Touch:** `Sources/LecternPlayer/PlayerModel.swift`, `PlayerControls.swift`,
  `PlayerMemory.swift`, `PlayerView.swift`, new test file.
- **Do:** `speeds` becomes `[1, 1.25, 1.5, 1.75, 2, 2.5, 3]`. `<` and `>`
  (plain keys, off while typing a search) step down and up, clamped at the ends,
  through a pure `PlayerModel.speed(after:steppingBy:)`. A speed change shows
  "1.75×" over the video for about 1 s, then fades. `PlayerMemory` saves
  the speed per course (`playerSpeed.course.<id>`) and the player starts at
  that speed. Add a public static `PlayerMemory.savedSpeed(courseID:defaults:)`
  for T-45.
- **Done when:** tests for stepping (ends clamp) and the save and restore round trip pass.

### T-34 Transcript search navigation · H · U-9
- **Touch:** `Sources/LecternPlayer/TranscriptPanel.swift`, new test file;
  `PlayerModel.swift` only to add one pure helper.
- **Do:** In transcript search, next and previous match with Return and
  Shift-Return in the field, ⌘G and ⇧⌘G, and up and down buttons with an
  "3 of 12" count. Matches wrap around. When the viewer has scrolled away from
  the current line, a "Back to current line" button appears and jumps back
  (keep the existing 6 s resume). Wrapping logic in a pure function
  `nextMatch(from:in:forward:) -> Int?`.
- **Done when:** tests for the wrap-around function pass.

### T-35 Library lengths, time left, sidebar counts · H · U-2 (part), U-6
- **Touch:** `Sources/LecternApp/LibraryListing.swift`, `LibraryView.swift`,
  `LibraryModel.swift`, `LibraryCalendarView.swift`, new test file.
- **Do:** Each row shows its length ("1 h 18 min", from `Recording.duration`;
  nothing when 0). An in-progress row shows the time left at 1× ("38 min
  left"). Each course in the sidebar shows its unwatched count as a badge
  (visible recordings only, junk and hidden sections excluded; no badge at 0).
  Pure functions for the duration text, time left, and the count.
- **Done when:** tests for the three functions pass, including 0 and
  under-1-minute durations.

### T-36 Notifications and launch at login · H · U-14, U-15
- **Touch:** new `Sources/LecternApp/AppNotifications.swift`,
  `SettingsView.swift`, `AppModel.swift` (only `watchLibraryUpdates` and
  `start`), new test file.
- **Do:** After each library update, compare followed visible recordings with
  the previous snapshot through a pure `arrivals(before:after:) ->
  [Arrival]` (new recording; transcript state became final). The first
  snapshot after launch notifies nothing. Post one `UNUserNotificationCenter`
  notification per arrival ("New: DEMO 301 · Lecture 06", "Final transcript:
  …"), asking permission the first time one is sent. Settings gets two
  switches: "Notify about new recordings" (UserDefaults, on by default) and
  "Open at login" (`SMAppService.mainApp`, showing its real status).
- **Done when:** tests for `arrivals` pass (new, became final, unchanged, first
  snapshot).

### T-37 Volume, mute, focus mode · H · U-5 · depends: T-33
- **Touch:** `Sources/LecternPlayer/PlayerModel.swift`, `PlayerControls.swift`,
  `PlayerView.swift`, `PlayerMemory.swift`, new test file.
- **Do:** A volume slider in a popover on a speaker button; `m` mutes and
  unmutes; volume saved app-wide (`playerVolume`). Focus mode (`f` key and a
  button) shows only the big panel and hides the transcript and the other
  panels; leaving restores the layout as it was, and focus mode itself is not saved
  into the course layout. ⌃⌘F toggles full screen of the window.
- **Done when:** a test that entering and leaving focus restores the layout,
  and a volume save and restore test, pass.

### T-38 Play next unwatched, reuse the player window · H · U-1, U-10 · depends: T-35
- **Touch:** `Sources/LecternApp/LecternApp.swift`, `PlayerPlaceholderView.swift`,
  `LibraryView.swift`, `LibraryListing.swift`, `AppModel.swift` (one
  function), new test file.
- **Do:** A pure `nextToWatch(in: [Recording], status:) -> Recording?`: the
  oldest in-progress, else the oldest unwatched, visible recordings only. A
  "Play Next" toolbar button and ⌘↩ in the library opens it. In the
  player, within the last 30 s (or at the end), show "Next: <name>" with a
  Play button and a 10 s countdown that can be cancelled; it loads into the
  **same** window. Opening a recording from the library while a player window
  is open replaces that window's recording instead of opening another
  window (one player window).
- **Done when:** tests for `nextToWatch` pass (in-progress wins, oldest first,
  none left).

### T-39 Media keys and Now Playing · H · U-13 · depends: T-37
- **Touch:** new `Sources/LecternPlayer/NowPlaying.swift`, `PlayerModel.swift`
  (hooks only), new test file.
- **Do:** `MPRemoteCommandCenter` play, pause, toggle, skip forward and back
  (10 s), and change position, driving the `PlayerModel`; `MPNowPlayingInfoCenter`
  gets title, duration, elapsed, and rate, updated on play, pause, seek, and
  speed change (not every tick). Remove the handlers in `stop()`. Keep the
  T-30 rate-change debug log. Put the info dictionary building in a pure
  function.
- **Done when:** a test on the info dictionary passes. Note in
  `PLAYER_NOTES.md` that headphone commands now reach Lectern on purpose,
  which matters for manual check 8.

### T-40 Playback menu and key help · H · U-8 · depends: T-37
- **Touch:** `Sources/LecternApp/LecternApp.swift`, new
  `Sources/LecternApp/PlaybackCommands.swift`, new
  `Sources/LecternPlayer/KeyHelp.swift`, `PlayerView.swift`, new test file.
- **Do:** A Playback menu (through `FocusedValue` of the key player window's
  `PlayerModel`) with every player action and its shortcut: play, back and
  forward, speed up and down, captions, transcript, search, panels 1–3,
  mute, focus. Items are disabled with no player window. `?` in the player
  shows an overlay listing all keys from one shared list
  (`KeyHelp.entries`), which the menu also uses for its titles. Esc closes it.
- **Done when:** a test that `KeyHelp.entries` has no duplicate keys passes.

### T-41 Swap in the final transcript · H · U-7 · depends: T-39
- **Touch:** `Sources/LecternPlayer/PlayerModel.swift`,
  `Sources/LecternApp/PlayerPlaceholderView.swift`, `AppModel.swift` (one
  function), new test file.
- **Do:** First check whether the player keeps the transcript it opened with.
  If it does: `transcript` and `transcriptLabel` become settable through
  `replaceTranscript(_:state:)`, which keeps the position and recomputes the
  current line. The player window, on a library update, reloads the
  recording's transcript when its state went from temporary to final, and
  swaps it in place with a short "Final transcript loaded" note.
- **Done when:** a test that replacing keeps the current time and picks the
  right current segment passes.

### T-42 Skip to the start of class · H · U-4 · depends: T-39
- **Touch:** `Sources/LecternPlayer/PlayerModel.swift`, `PlayerControls.swift`,
  new test file.
- **Do:** Pure `classStart(in: [TranscriptSegment]) -> Double?`: the start of
  the first segment after which speech is steady (for example the first of 3
  segments within 60 s whose texts are not duplicates of each other), only if
  it's after 60 s, else nil. In the first minutes of an unstarted recording,
  show a "Skip to start (m:ss)" button that seeks there. It never plays on its
  own.
- **Done when:** tests pass for an empty transcript, a transcript starting at
  once, and one with 5 minutes of repeated "Okay." first.

### T-43 Floating mini player · H · U-16 · depends: T-40
- **Touch:** new `Sources/LecternPlayer/MiniPlayer.swift`, `PlayerView.swift`,
  `PlayerControls.swift`, new test file.
- **Do:** A button and `p` key open a small floating window
  (`NSPanel`, `.floating` level, all Spaces, resizable, about 480×270) showing
  one panel cropped from the same `AVPlayer` (reuse `CroppedVideoView`), slides by
  default, with a menu to choose the panel and a play and pause button. It closes
  with the player window. Its panel choice is saved (`miniPlayerPanel`).
- **Done when:** a test for the panel choice save and restore passes; manual look
  noted as not checked.

### T-44 Vim keys · H · U-11 · depends: T-38, T-40, T-43
- **Touch:** `Sources/LecternApp/LibraryView.swift`, `LibraryCalendarView.swift`,
  `Sources/LecternPlayer/TranscriptPanel.swift`, `KeyHelp.swift`, new test file.
- **Do:** In the library: j/k move the row selection, Enter plays, `x`
  toggles watched, `/` focuses the filter, g/G top and bottom. In the transcript:
  j/k move a highlighted line, Enter seeks there. Plain keys are off in text
  fields. Add them to `KeyHelp.entries`. No `:` command bar yet.
- **Done when:** a test for the clamped selection-move function passes and
  `KeyHelp` still has no duplicates per context.

### T-45 Time left at your speed · H · U-2 (rest) · depends: T-33, T-35
- **Touch:** `Sources/LecternApp/LibraryListing.swift`, `LibraryView.swift`,
  new test file.
- **Do:** When the course has a saved speed other than 1×, the time left reads
  "38 min left · 19 at 2×", from `PlayerMemory.savedSpeed`.
- **Done when:** tests for the text at 1× and 2× pass.

### T-46 Lecture quiz · O · done
- **Branches:** `quiz/core` (`Sources/LecternQuiz/`, `LecternCore/Models/Quiz.swift`,
  `Tests/LecternQuizTests/`), `quiz/player` (`QuizSession`, `QuizCard`, the
  `PlayerModel` hooks, Q), and `quiz/app` (Settings, `QuizService`, the player
  window wiring, docs). Merged as `feature/lecture-quiz`, then `quiz/app`.
- **Exception to rule 5:** the app may run the local `claude` CLI through
  `LecternQuiz`, and nowhere else. See IMPLEMENTATION_PLAN.md §1.
- **Did:** a free-response stop about every 5 minutes at a natural break; Opus
  writes the questions once per lecture, cached by transcript fingerprint;
  the grading model from Settings (Sonnet by default) grades each answer, read
  at grading time; reveal after 2 tries, skip, replay; outcomes logged in
  `Application Support/Lectern/quizzes/outcomes.jsonl`. The write runs in the
  player window's load task and stops when the window closes or changes
  recording. Debug builds give the Dev menu's test lecture sample questions and
  a word-count grader, with no Claude.
- **Done when:** `swift build --build-tests`, `swift test --skip-build`, and
  `tools/build-app.sh debug` pass. The by-eye checks are owed (HANDOFF.md).

## Manual checks

Done by the owner, with a session at hand to fix what turns up. Not task
cards.

1. **By eye:** the main window through `tools/run-dev.sh`, and the player's
   "Not yet checked" list in `PLAYER_NOTES.md`.
2. **First real run:** the §12 checklist in IMPLEMENTATION_PLAN.md on real
   data: onboarding, play a real recording, a fresh lecture going temporary →
   final, and a publish to `lectern-library`. This is the first real run of
   T-17 discovery, T-19's HTTP download, and T-22's push.
3. **Slide sync:** DEMO 301's `Lecture` subfolder against
   `~/Documents/lecture-transcripts` (read only), with LibreOffice for any
   `.pptx` (T-21).
4. **Migration:** the import from Settings, dry run reviewed, then approved
   (T-23).
5. **Failure paths:** Leccap session expiry, a tool launch ending on a Canvas
   sign-in page, a dropped connection mid-playback, real 429 or 503, and
   whether the player's read-ahead (about 470 MB in the first minute) needs a
   limit.
6. **Google re-sign-in:** on or after 2026-11-09, rerun the check in
   `Sources/LecternSlides/Google/README.md` (T-20).
7. **Daily use:** a week of lectures without touching Terminal (milestone
   M9).
8. **Playback stops:** run a debug build until playback stops, and compare the
   reason logged for the rate change (T-30) with what happened. Record the result
   in `PLAYER_NOTES.md`.
9. **Lecture quiz:** the checks listed in HANDOFF.md, "Lecture quiz" (T-46).
