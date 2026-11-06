# UI backlog

Usability and look improvements to build later. Found on 2026-11-05 by
reading `LibraryView`, `PlayerView`, `PlayerControls`, and `TranscriptPanel`
against the two main uses recorded in [../PRODUCT.md](../PRODUCT.md):
watching the same day as class, and catching up on missed lectures. Nothing
here is built yet. When an item becomes a task card in
[ORCHESTRATION.md](ORCHESTRATION.md), note the card number here, and remove
the item once it ships.

Suggested first batch: U-1, U-2, U-3, U-8.

## Theme

Course colours (formerly U-0) are built: see [../DESIGN.md](../DESIGN.md).

## Catching up

**U-1 Play next unwatched.** One key or button in the library resumes the
oldest in-progress or unwatched recording of the selected course. At the end
of a recording, the player offers "Next: Lecture 06" (or plays it after a
short countdown that can be cancelled).

**U-2 Lengths and time left.** Library rows show each recording's duration,
and for one in progress, the time left at the current speed ("38 min left ·
19 at 2×").

**U-3 Faster speeds, speed keys.** Add 2.5× and 3× to `PlayerModel.speeds`
(now `[1, 1.25, 1.5, 1.75, 2]`), and `<` / `>` keys to step the speed, shown
briefly over the video.

**U-4 Skip to the start of class.** Recordings often open with minutes of an
empty room. The transcript cleanup already finds the repeated-phrase loops
before class; use that to offer a "Skip to start" button, or start there on
first play.

**U-5 Volume, mute, focus mode.** A volume control and mute key (`m`), and a
focus mode where the big panel fills the window (and full screen).

## Same day

**U-6 New and unwatched counts in the sidebar.** Each course in the library
sidebar shows its unwatched count, so a new recording is visible without
clicking into the course.

**U-7 Swap in the final transcript while watching.** If Leccap's final
transcript arrives while a recording plays on the temporary one, offer to
switch (or switch in place, keeping the position). From reading the code, the
player keeps the transcript it opened with; check this before building.

## Everywhere

**U-8 Playback menu and key help.** A Playback menu in the menu bar listing
every player action with its shortcut (space, arrows, 1–3, C, T, ⌘F), so
they can be found. A `?` overlay listing all keys, which suits the vim
theme.

**U-9 Search match navigation.** In transcript search, next and previous
match (`n` / `N`, and ⌘G / ⇧⌘G). A "Back to current line" button when the
viewer has scrolled away, instead of only resuming after 6 seconds.

**U-10 Reuse the player window.** Opening another recording (including from
U-1) can replace the current player instead of opening one window per
recording.

**U-11 Vim keys.** Confirmed wanted (see PRODUCT.md): j/k through library
rows and transcript lines, Enter to play, `x` to toggle watched, `/` to
filter or search, g/G for top and bottom, and a `:` command bar. The mouse
and existing Mac shortcuts keep working, and plain keys are off while a text
field is focused (as `plainKey` in `PlayerControls` already does).
