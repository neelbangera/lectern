# Product

<!-- impeccable:product-schema 1 -->

## Platform

macos

Native Mac app in Swift and SwiftUI (macOS 15+). No web, iPhone, iPad, or Windows version.

## Users

One person: the owner, a University of Michigan student, on their own Mac. Two situations dominate:

- **Same day.** Opening Lectern soon after class to rewatch a lecture, often while only the temporary transcript exists.
- **Catching up.** Working through lectures they missed, usually whole and at 1.5–2×, marking each watched and moving on to the next.

Exam review and look-ups beside homework happen, but they aren't the main job the interface is built around.

## Product Purpose

Replace opening Leccap in a browser. Courses and lectures are already there with trustworthy names; pick one and it plays, with camera, slides, and whiteboard as separate panels and a cleaned, clickable transcript beside them. Success: the owner never opens Leccap, always knows what they haven't watched yet, and gets from launch to playing in a couple of keystrokes.

## Positioning

A player built for lecture recordings, not general video: Leccap's single frame is split into resizable panels on one clock, transcripts are cleaned with each course's own slide vocabulary, and every recording gets a standard name (`DEMO 301 · Lecture 05 · Mapping ER to Relational`). Everything runs locally; no AI or cloud service is used by the app.

## Operating Context

- Library window (courses on the left, recordings newest first, watched state, filters) and one player window per recording.
- Transcripts move from **temporary** (local, minutes after class) to **final** (Leccap's, hours later); the state is shown on every recording.
- The owner uses **Brave**, not Chrome, for any browser step (sign-in debugging).
- Course material and generated context live outside git; media never gets committed.

## Capabilities and Constraints

- Built: library with watch marks, unwatched filter, hide and rename, section filter; player with panel layout memory per course, position memory per lecture, transcript search, copy and save, captions with a style menu, speed up to 2×, keys space, arrows, 1–3, C, T, ⌘F.
- Not planned: notes, summaries, flashcards, in-app search across lectures, sharing, cloud transcription.
- Later: export for VLC/IINA, offline downloads.
- **Keyboard: vim-style control is wanted** (confirmed 2026-11-05): j/k through lists and transcript lines, `/` to search, g/G for top and bottom, and a `:` command bar. The mouse and the existing Mac shortcuts keep working.

## Brand Commitments

- **Visual direction (owner, 2026-11-05):** keep the current native Mac look (system font, stock controls); it reads as hand-made. The fix for blandness is a small amount of colour: one hue per course (see DESIGN.md). Bolder terminal/vim themes, all-monospace type, and statuslines were mocked and turned down as doing too much. Vim-style keys are still wanted (see Capabilities).
- Name: Lectern. Copy is plain, short, and specific (see `docs/OVERVIEW.md`).

## Evidence on Hand

- Product and decisions: `docs/OVERVIEW.md`; player measurements and behavior: `docs/PLAYER_NOTES.md`.
- No screenshots, icons, or brand assets beyond the app itself. Real recordings, URLs, and transcripts are private and must never appear in committed fixtures or docs.

## Product Principles

1. **Launch to playing in seconds.** The next unwatched lecture should be one keystroke away.
2. **Names and states you can trust.** Watched, in progress, temporary, final: always visible, never ambiguous.
3. **Keyboard first, mouse welcome.** Every common action has a key; nothing requires one.
4. **The lecture is the content.** Chrome recedes around the video and transcript.
5. **Local and private.** Nothing about the interface implies a cloud service or sharing.

## Accessibility & Inclusion

No product-specific requirement established beyond macOS norms: honor Reduce Transparency (fall back to solid), Increase Contrast, and Reduce Motion, and keep text contrast at WCAG AA in both themes.
