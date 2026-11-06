---
name: Lectern
description: A plain native Mac library and player for lecture recordings, with one colour per course.
colors:
  course-orange-dark: "#e0a060"
  course-orange-light: "#a65a00"
  course-green-dark: "#9ece6a"
  course-green-light: "#3f7d20"
  course-purple-dark: "#bb9af7"
  course-purple-light: "#7a4fc9"
  course-pink-dark: "#f7768e"
  course-pink-light: "#c4314b"
  course-teal-dark: "#5fc4c0"
  course-teal-light: "#0a7a7a"
  course-yellow-dark: "#e5c07b"
  course-yellow-light: "#8a6d00"
  course-light-blue-dark: "#7dcfff"
  course-light-blue-light: "#0a6fa8"
  course-blue-dark: "#7aa2f7"
  course-blue-light: "#2e5bd8"
  course-indigo-dark: "#9aa5ff"
  course-indigo-light: "#4b4fc9"
  course-red-dark: "#ff7b72"
  course-red-light: "#c0392b"
  course-mint-dark: "#7fd6b0"
  course-mint-light: "#1f7a5c"
  course-brown-dark: "#c8a07e"
  course-brown-light: "#8a5a3c"
typography:
  sidebar-course:
    fontFamily: "SF Pro (system)"
    fontSize: "13pt"
    fontWeight: 700
  row-title:
    fontFamily: "SF Pro (system)"
    fontSize: "13pt"
    fontWeight: 400
  row-subtitle:
    fontFamily: "SF Pro (system)"
    fontSize: "11pt"
    fontWeight: 400
  data:
    fontFamily: "SF Pro (system), monospaced digits"
    fontSize: "11pt"
    fontWeight: 400
rounded:
  selection: "6pt"
  caption: "6pt"
components:
  sidebar-course-selected:
    textColor: "{colors.course-orange-dark}"
    rounded: "{rounded.selection}"
---

# Design System: Lectern

## Overview

Lectern looks like a well-made stock Mac app: system font, system colours, standard SwiftUI lists, toolbars, and controls. The owner likes that it reads as hand-made, and turned down bolder redesigns (a terminal theme, all-monospace type, statuslines, new chrome) on 2026-11-05 because they did too much. The one addition is **course colour**: each followed course gets one hue, and that hue marks which course you're looking at. Nothing else is decorated.

Keep it this way. A change that makes Lectern look less like a native Mac app needs the owner's go-ahead.

## Colors

**Neutrals are the system's.** Backgrounds, text, separators, and selection come from SwiftUI and AppKit semantic colours (`.primary`, `.secondary`, `.tertiary`, `.separator`, window and list backgrounds), so light mode, dark mode, Increase Contrast, and Reduce Transparency all work with no extra code. Never hard-code a grey.

**Course colours.** Twelve colours: orange, green, purple, pink, teal, yellow, light blue, blue, indigo, red, mint, and brown (`CourseColor.swift`). Each has a light-mode and a dark-mode shade, which are the frontmatter tokens. Red is a course colour only; errors use the system red, never a course swatch.

The owner picks each course's colour in Settings > Courses or from the course's right-click menu in the sidebar. Until they do, a newly followed course gets the first colour no other course is using, in the order above. The blues come after the first six, so a colour the owner didn't choose isn't confused with the blue unwatched dot. Once all twelve are taken, they repeat in order. The colour is saved by course id in UserDefaults (`courseColors`), so it never changes when other courses are added or dropped. Two courses may share a colour if the owner picks that. The choice is limited to these twelve, not a free colour picker, so every colour stays readable in both modes.

The course colour appears in these places:

- a dot beside each course in the library sidebar;
- a thin bar at the start of each recording row, and the colour of each recording on the calendar, so courses can be told apart in All Courses;
- the player window's tint (`.tint`), which colours the seek bar, toggled control buttons, and the current transcript line in place of the system accent.

It never fills a background, never colours body text or subtitles, and never stands in for a state colour.

## Typography

System font (SF Pro) throughout, using SwiftUI text styles so Dynamic Type and system changes carry through:

- sidebar course code: `.headline`; term below it: `.caption`, `.secondary`;
- recording name: `.body`; date and instructor or section: `.caption`, `.secondary`;
- transcript state ("Final transcript"): `.caption`, `.secondary`;
- times and durations: `.monospacedDigit()` on the system font, never a monospaced typeface.

No custom or bundled fonts.

## Layout

Standard `NavigationSplitView`: followed courses in the sidebar (about 200 pt wide), recordings newest first in the detail list. Banners sit full width above the split view. The player is its own window: panels on the left, transcript on the right, controls along the bottom (see `docs/PLAYER_NOTES.md` for panel geometry). Spacing is SwiftUI's default list and stack spacing.

## Elevation & Depth

Flat, apart from what macOS draws itself: window shadows, sidebar material, popovers, and sheets. Captions over video use a dark rounded box (see `CaptionStyle`). No added shadows, glows, or gradients.

## Shapes

System shapes: rounded list selection, rounded buttons, and the 6 pt caption box. Circles are reserved for the watch mark.

## Components

- **Recording row:** the course's colour bar, the watch mark, the name with the subtitle under it, and the transcript state on the right. Hidden rows are shown at half opacity.
- **Watch mark:** a system-blue dot for unwatched, a progress ring for started, and a `.tertiary` checkmark for watched. The three are different shapes, so colour is never the only signal.
- **Sidebar course row:** the course's colour dot, then the course code (`.headline`) above the term (`.secondary`). Its right-click menu has a **Colour** submenu listing the twelve colours by name, with a checkmark on the current one.
- **Course colour picker in Settings:** in each course's section under Courses, a **Colour** picker (a standard `Picker` with a swatch and name for each colour) sits alongside the discussion section and slide folder pickers. It changes the same saved value as the sidebar menu, and the change shows right away in the library and any open player.
- **Player controls:** stock SwiftUI buttons, toggles, slider, and menus, tinted with the course colour through the window's tint.

## Do's and Don'ts

- **Do** let SwiftUI and the system decide neutrals, fonts, control styles, and materials.
- **Do** keep each course's colour the same everywhere: sidebar, list, calendar, and player.
- **Don't** add a second accent, coloured backgrounds, gradients, or glow.
- **Don't** use monospaced typefaces for looks; use monospaced digits for numbers only.
- **Don't** colour the recording names, subtitles, or transcript text.
- **Don't** add terminal chrome (statuslines, mode labels, command prompts) unless the owner asks for it.
