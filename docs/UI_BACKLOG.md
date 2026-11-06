# UI backlog

Usability and look improvements to build later. Found on 2026-11-05 by
reading `LibraryView`, `PlayerView`, `PlayerControls`, and `TranscriptPanel`
against the two main uses recorded in [../PRODUCT.md](../PRODUCT.md):
watching the same day as class, and catching up on missed lectures. When an item becomes a task card in
[ORCHESTRATION.md](ORCHESTRATION.md), note the card number here, and remove
the item once it ships.

All items below were built on 2026-11-05 as cards T-33 to T-45 (numbers on each item) and haven't been checked by eye yet. Known gaps are in the Status table in [ORCHESTRATION.md](ORCHESTRATION.md). Remove an item once the owner has checked it.

## Theme

Course colours (formerly U-0) are built: see [../DESIGN.md](../DESIGN.md).

## Catching up

**U-1 Play next unwatched (T-38).** One key or button in the library resumes the
oldest in-progress or unwatched recording of the selected course. At the end
of a recording, the player offers "Next: Lecture 06" (or plays it after a
short countdown that can be cancelled).

**U-2 Lengths and time left (T-35, T-45).** Library rows show each recording's duration,
and for one in progress, the time left at the current speed ("38 min left ·
19 at 2×").

**U-3 Faster speeds, speed keys (T-33).** Add 2.5× and 3× to `PlayerModel.speeds`
(now `[1, 1.25, 1.5, 1.75, 2]`), and `<` / `>` keys to step the speed, shown
briefly over the video.

**U-4 Skip to the start of class (T-42).** Recordings often open with minutes of an
empty room. The transcript cleanup already finds the repeated-phrase loops
before class; use that to offer a "Skip to start" button, or start there on
first play.

**U-5 Volume, mute, focus mode (T-37).** A volume control and mute key (`m`), and a
focus mode where the big panel fills the window (and full screen).

## Same day

**U-6 New and unwatched counts in the sidebar (T-35).** Each course in the library
sidebar shows its unwatched count, so a new recording is visible without
clicking into the course.

**U-7 Swap in the final transcript while watching (T-41).** If Leccap's final
transcript arrives while a recording plays on the temporary one, offer to
switch (or switch in place, keeping the position). From reading the code, the
player keeps the transcript it opened with; check this before building.

## Everywhere

**U-8 Playback menu and key help (T-40).** A Playback menu in the menu bar listing
every player action with its shortcut (space, arrows, 1–3, C, T, ⌘F), so
they can be found. A `?` overlay listing all keys, which suits the vim
theme.

**U-9 Search match navigation (T-34).** In transcript search, next and previous
match (`n` / `N`, and ⌘G / ⇧⌘G). A "Back to current line" button when the
viewer has scrolled away, instead of only resuming after 6 seconds.

**U-10 Reuse the player window (T-38).** Opening another recording (including from
U-1) can replace the current player instead of opening one window per
recording.

**U-11 Vim keys (T-44).** Confirmed wanted (see PRODUCT.md): j/k through library
rows and transcript lines, Enter to play, `x` to toggle watched, `/` to
filter or search, g/G for top and bottom, and a `:` command bar. The mouse
and existing Mac shortcuts keep working, and plain keys are off while a text
field is focused (as `plainKey` in `PlayerControls` already does).

## Added 2026-11-05

**U-12 Remember speed (T-33).** Save the speed per course, as the layout is, so a
course watched at 1.75× opens at 1.75×.

**U-13 Media keys and Now Playing (T-39).** The play/pause key and headphone
controls drive Lectern, and the recording shows in Control Center's Now
Playing. Watch the open T-11 question: playback stopped by itself in 3 of 7
runs, probably from headphone commands.

**U-14 New-recording notifications (T-36).** A Mac notification when a new
recording appears in a followed course, or its final transcript arrives.
Can be turned off in Settings.

**U-15 Launch at login (T-36).** A Settings switch that opens Lectern at login, so
the background check runs without opening the app.

**U-16 Floating mini player (T-43).** A small always-on-top window showing one
panel (slides by default), for taking notes in another app.
