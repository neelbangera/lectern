# Lectern

A native macOS app for watching University of Michigan lecture recordings from
Leccap. Lectern finds your courses from Canvas, streams Leccap recordings into
resizable camera, slides, and whiteboard panels, and builds cleaner transcripts
locally on your Mac.

## Install

### Option 1: Download from GitHub Releases

1. Download the latest `Lectern-<version>-macos-arm64.dmg` from
   [GitHub Releases](https://github.com/neelbangera/lectern/releases).
2. Open the `.dmg` and drag **Lectern** into **Applications**.
3. Because releases are currently ad-hoc signed (not Apple-notarized), clear the
   macOS quarantine attribute once in Terminal before opening:
   ```sh
   xattr -dr com.apple.quarantine /Applications/Lectern.app
   ```
4. Open **Lectern** from Applications.

No Homebrew, `ffmpeg`, Python, manual `uv` install, or Google Cloud setup is
needed. Audio extraction uses macOS's built-in AVFoundation/Core Audio, local
Parakeet transcription automatically downloads a SHA-256-verified standalone
`uv` binary into `~/Library/Application Support/Lectern/bin/` on first use, and
Google Drive sign-in works out of the box.

### Option 2: Install from source (one command)

Requires Xcode Command Line Tools (`xcode-select --install`). The first build
compiles GRDB and takes a few minutes.

```sh
curl -fsSL https://raw.githubusercontent.com/neelbangera/lectern/main/install.sh | zsh
```

Or from a local clone:

```sh
git clone https://github.com/neelbangera/lectern.git
cd lectern
./install.sh
```

`install.sh` checks macOS 15+, compiles a clean release `Lectern.app`, and
installs it to `/Applications/Lectern.app` (falling back to
`~/Applications/Lectern.app` if `/Applications` is not writable). Pass
`--sign-local` to create a local self-signed certificate so macOS keeps keychain
approvals across rebuilds. No Homebrew is required.

## Requirements

- **macOS 15.0 (Sequoia) or newer**
- **Apple Silicon** (M1/M2/M3/M4) recommended — playback and Leccap transcripts
  work on Intel Macs, while local temporary transcription (`parakeet-mlx`)
  requires Apple Silicon
- **No Homebrew or external CLI tools required** — audio extraction uses native
  macOS AVFoundation/`afconvert`, and local temporary transcription
  automatically downloads a verified standalone `uv` runtime on first use
- **Optional:**
  - **Git** (Xcode Command Line Tools) only if you mirror your library to a
    private GitHub repository
  - **LibreOffice** (from [libreoffice.org](https://www.libreoffice.org) or
    `brew install --cask libreoffice`) to convert `.pptx` slide decks to PDF
  - **Claude Code** (`claude`, signed in with your Claude account) for
    in-player lecture questions (can be turned off in Settings)

## First launch

1. **Sign in to UMich.** Lectern can borrow your existing UMich Canvas session
   from your browser (Chrome, Brave, Arc, Edge, Vivaldi, Opera, Chromium, or
   Firefox), open your Chromium browser to sign in, or use its built-in UMich
   sign-in window. Lectern never sees or stores your password.
2. **Choose courses and discussion sections.** Pick which Canvas courses to
   follow and which discussion section you attend (or All / None).
3. **Google Drive slides (optional).** Sign in with your Google account during
   onboarding (or later in **Settings → Accounts**) to sync course slide
   folders read-only — no Google Cloud setup needed. You can also click **Skip
   for Now** to start watching right away.
4. **Private GitHub library mirror (optional).** Point **Settings → Library** at
   your own private git repository checkout (for example
   `~/Documents/lectern-library`) to mirror final transcripts and slides for AI
   study chats.

## Features

- **Automatic discovery & clean names.** Finds courses from Canvas and new
  recordings from Leccap automatically. Names lectures consistently
  (`DEMO 301 · Lecture 05 · Topic`), groups by week with a calendar view, hides
  empty/junk recordings, tracks watch progress and time remaining at your
  playback speed, and keeps manual renames.
- **Multi-panel native player.** Streams Leccap's composite MP4 (with a local
  6 GB LRU video cache for instant seeking at any speed), crops camera and
  slides into resizable, hideable, swappable panels alongside the time-synced
  whiteboard image series, and adds captions, Focus mode, and a Mini Player.
  Remembers panel layout per course and playback position per lecture.
- **Local transcript cleanup & instant temporary transcripts.** Cleans Leccap
  captions on your Mac by removing repeat loops, fixing course terminology from
  slide vocabulary, and applying per-course `corrections.tsv` rules. While
  Leccap's captions are still processing after class, Lectern makes a local
  temporary transcript with NVIDIA Parakeet (`parakeet-mlx`) and replaces it
  once Leccap's final captions arrive.
- **In-player lecture questions (optional).** Pauses roughly every 5 minutes at
  a natural break for a free-response check graded via your local Claude Code
  CLI, with configurable writing/grading models and thinking effort in
  **Settings → Lecture questions**. Press `Q` or disable in Settings to turn
  questions off.
- **Built-in GitHub Releases updater.** Checks GitHub Releases automatically
  on launch (configurable in **Settings → General** or via **Lectern → Check
  for Updates…**). When a newer version is out, an update banner appears with
  one-click **Update** that verifies the `.dmg` against GitHub's SHA-256 digest,
  swaps `Lectern.app`, and relaunches while keeping all your library data
  intact.

## Keyboard shortcuts

Press `?` in the player anytime to view the in-app shortcut overlay.

| Scope | Key | Action |
| --- | --- | --- |
| Player | `Space`, `←` / `→` | Play/pause, skip ±10 seconds |
| Player | `<` / `>` | Slower / faster playback speed (up to 2×) |
| Player | `1` / `2` / `3` | Toggle Camera, Slides, Whiteboard panels |
| Player | `C`, `T`, `⌘F` | Toggle captions, toggle transcript, search transcript |
| Player | `F`, `⇧F`, `P`, `M` | Full screen, Focus mode, Mini Player, Mute |
| Player | `Q`, `?` | Toggle lecture questions, show keyboard shortcuts |
| Library | `J` / `K`, `G` / `⇧G` | Move down/up, jump to first/last recording |
| Library | `Return`, `X` | Play selected recording, toggle watched/unwatched |
| Transcript | `J` / `K`, `Return` | Move down/up a line, seek to highlighted line |

## How it works

```text
Lectern (UMich session via browser or built-in sign-in)
  -> Canvas: active courses with Lecture Recordings (Leccap)
  -> Leccap course pages: recordings, dates, sections, junk filtering
  -> Leccap product API: MP4 URL, camera/slides crop rects, whiteboard, captions
  -> Background worker:
       - extracts compressed speech audio (native AVFoundation)
       - writes temporary local transcript (Parakeet via auto-installed `uv` + `afconvert`)
       - swaps in cleaned Leccap transcript once ready
       - optionally syncs course slides (Google Drive) & mirrors final text to your private git repo
```

## Privacy and data isolation

All personal data, sign-in sessions, and course material stay on your Mac and
completely outside this repository. Nothing personal is committed to git or
embedded into release builds.

| Data | Location on your Mac |
| --- | --- |
| Library database, transcripts, audio, slides, vocabulary | `~/Library/Application Support/Lectern/` |
| Sign-in cookies & Google tokens (mode `0600`) | `~/Library/Application Support/Lectern/credentials/` |
| Optional custom Google OAuth client ID (mode `0600`) | `~/Library/Application Support/Lectern/config/google-oauth.json` |
| Lecture quizzes & outcome logs | `~/Library/Application Support/Lectern/quizzes/` |
| Temporary video cache (LRU, capped at 6 GB) | `~/Library/Caches/Lectern/videos/` |
| App preferences & playback positions | `~/Library/Preferences/com.neelbangera.lectern.plist` |
| Optional mirrored course library | Any private local git repo you choose in Settings |

Release artifacts built by `tools/package-release.sh` and GitHub Actions are
automatically audited to confirm they contain no private credentials, databases,
or local machine paths.

## Troubleshooting & uninstall

- **"Apple could not verify Lectern" / Gatekeeper warning:** Run
  `xattr -dr com.apple.quarantine /Applications/Lectern.app` once after
  downloading a `.dmg` release.
- **First temporary transcript takes a little longer:** The first time Lectern
  generates a temporary local transcript on a fresh Mac, it automatically
  downloads a verified standalone `uv` binary (~16 MB), a managed Python
  runtime, `parakeet-mlx`, and the Parakeet model. Subsequent lectures reuse
  them locally with no network.
- **Browser keychain prompt during UMich sign-in:** When borrowing cookies from
  Chrome/Arc/Edge, macOS asks once to allow reading the browser's Safe Storage
  key. Click **Always Allow**, or use **Sign In Here Instead** to sign in inside
  Lectern's own window.
- **Uninstall:** Delete `/Applications/Lectern.app`. To also remove all local
  data, cached videos, and saved sign-ins:
  ```sh
  rm -rf ~/Library/Application\ Support/Lectern ~/Library/Caches/Lectern
  defaults delete com.neelbangera.lectern
  ```

## Development

```sh
swift build --build-tests && swift test --skip-build   # run unit tests (Swift Testing)
tools/run-dev.sh                                       # debug app with isolated fake data
tools/build-app.sh release --install                   # build and install to /Applications
tools/package-release.sh 0.3.0                         # build clean .dmg in dist/
```

### Project structure

```text
Sources/          Swift package targets (app, core, Leccap, player, worker,
                  transcripts, slides, library, quiz); each folder has a README
Tests/            unit tests per target and synthetic fixtures
tools/            build, release packaging, signing, and Parakeet helper scripts
transcription/    Python reference for the transcript fixes
docs/             product overview, implementation plan, setup guide
install.sh        one-command user installer for macOS 15+
```

See [docs/OVERVIEW.md](docs/OVERVIEW.md) for product behavior and
[docs/IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md) for architecture.
