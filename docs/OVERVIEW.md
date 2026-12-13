# Lectern: product overview

A plain-language description of what Lectern is, how it behaves, and every
decision made so far. For how it will be built, see
[IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md).

## What Lectern is

Lectern is a personal Mac app for rewatching University of Michigan lecture
recordings. It replaces opening Leccap in a browser. You open Lectern, your
courses and lectures are already there with clear names, and you press play.

It does four jobs:

1. **Finds your lectures by itself.** It knows your courses from Canvas and
   checks Leccap for new recordings. You never open Leccap.
2. **Plays them better.** The instructor camera, the slides, and the
   whiteboard each get their own panel that you can resize, hide, or swap,
   like Leccap but in a proper app.
3. **Gives you cleaner transcripts.** It takes Leccap's transcript and fixes
   its common problems: phrases repeated over and over, and course words it
   hears wrong (for example "MangoDB" instead of "MongoDB").
4. **Keeps an organized library of each class,** on your Mac and in a private
   GitHub repository, so you can point an AI chat at it and ask questions
   about your courses.

It is for one person (you), on your Mac only.

## First launch

1. **Sign in to UMich.** A login window opens inside Lectern. You sign in with
   your UMich account and approve the Duo push. Lectern never sees or stores
   your password.
2. **Pick your courses.** Lectern lists your current Canvas courses that have
   lecture recordings (for example EECS 484 and EECS 491). You check the ones
   to follow.
3. **Pick your discussion section.** For each course with more than one
   recorded discussion section, Lectern asks which one you attend, showing the
   day and time ("012 · Fri 12:30"). You can also choose "All sections" or
   "None (lectures only)". Courses with only one section skip this.
4. **Connect Google Drive for slides.** You sign in with Google once and pick
   each course's slide folder. Lectern only reads; it never changes anything
   in Drive.
5. **Done.** Lectern fills the library with every existing lecture and keeps
   it up to date from then on.

You can change any of these later in Settings.

## Everyday use

- **Open Lectern.** It checks for new recordings and slides. New lectures
  appear in the library within minutes of Leccap publishing them.
- **Library.** Courses on the left. Each course lists its lectures and your
  discussion section's recordings, newest first, with standard names:

  - `EECS 484 · Lecture 05 · Mapping ER to Relational`, Tue Sep 15 · Almomani
  - `EECS 491 · Discussion 03 · Paxos`, Fri Sep 25 · Section 012

  Each item shows whether its transcript is temporary or final.
- **Player.** Pick a lecture and it starts playing right away (streamed, no
  waiting for a download). You see:
  - the **camera** panel (the instructor),
  - the **slides** panel,
  - the **whiteboard** panel, when that room records one,
  - the **transcript** beside the video, with the current line highlighted.
    Click a line's time to jump there; the text can be selected and copied.

  You can resize panels, hide them, or make any one the big view. Keys 1, 2,
  and 3 toggle them, like Leccap. Usual controls: play/pause, skip 10
  seconds, speed up to 2×. The whiteboard starts hidden when Leccap hides it
  for that recording. Lectern remembers each course's layout and where you
  stopped in each lecture.
- **Captions** over the video, using the same cleaned transcript, are not
  built yet.

## Names you can trust

Leccap's titles are messy ("Lecture recorded on 9/17/2026", "DISREGARD --
Empty discussion"). Lectern names everything the same way:

- **Course · Lecture or Discussion · number · topic**, plus the date and
  instructor or section underneath.
- Numbers follow the order of the course. When Leccap's title has no topic,
  Lectern takes it from that lecture's slides (slides are posted before
  class).
- Empty or junk recordings are hidden (you can still find them under "Show
  hidden").
- You can rename anything, and your name sticks. The name becomes the lecture's
  topic, and its file in the library moves to match.

## Discussion sections

Only your chosen discussion section shows up. Other sections aren't listed,
downloaded, or processed, and they don't go into your GitHub library. A
"Show all sections" switch reveals them if you missed your own section one
week.

## Transcripts

- **Right after a lecture:** Leccap's own transcript isn't ready for a few
  hours. Lectern makes a **temporary transcript** on your Mac in about 2
  minutes (free, nothing uploaded), so you can watch with a transcript
  straight away. It's marked as temporary.
- **A few hours later:** when Leccap publishes its transcript, Lectern cleans
  it and **replaces** the temporary one. This is the final transcript.
- **The cleanup** (free, on your Mac):
  - removes loops where Leccap repeats a phrase many times (common before
    class and during breaks),
  - corrects course words using vocabulary taken from that course's slides,
  - applies your own fixes for mistakes that keep recurring (you add them to
    a simple list, and they're fixed in every lecture).
- **Known limits:** a few mistakes that every speech system makes (for
  example "table" instead of "tuple") stay unless you add them to your fixes
  list. Real stutters ("and, and, and") get shortened.

No AI service or cloud transcription is used for transcripts. Everything
about them runs on your Mac. The one exception to "nothing leaves your Mac" is
the lecture questions below, which you can turn off.

## Slides

Lectern checks each course's Google Drive slide folder when it opens and
before each lecture. New or updated slides are downloaded, PowerPoint files
are turned into PDFs, and the slide text is pulled out so AI chats can read
it. This replaces the current once-a-day slide sync. If a deck's name needs
a look, or a file didn't sync, Lectern shows a banner for that course.

## Lecture questions

While a lecture plays, Lectern pauses about every 5 minutes at a natural
break (the end of a slide, an example, or a topic) and asks a free-response
question about what was just covered.

- **Answering:** you type an answer and press Check (⌘Return). Claude grades
  it. When it isn't enough yet, the feedback hints at what's missing without
  giving it away, and you revise. After 2 tries you can show the answer. You
  can skip any question, or replay the part it covers.
- **Writing the questions:** Opus writes a lecture's questions once, the
  first time you open it, and they're saved. Until they're ready (a few
  minutes for a long lecture), the lecture plays without stops and the
  question button says "Writing questions…". Closing the window or switching
  lectures stops the writing; it starts again next time. When the transcript
  changes (temporary → final), the next open writes new questions; the
  lecture on screen keeps the ones it has.
- **On the seek bar:** an orange question mark marks each question still
  ahead and a small grey tick each one you've answered. Hovering over the bar
  lists the question times. With questions off, the bar shows none.
- **Jumping around is free.** Dragging the bar, ±10 s, or clicking a
  transcript line never stops at a question, answered or not; only playing up
  to one does. Jumping while a question is open closes it and plays on; it
  comes back if you play up to it again. Skip on the question card gets you
  past one without jumping.
- **No questions** for recordings under about 4 minutes or without a
  transcript.
- **Answered questions stay answered.** One you passed or revealed doesn't
  stop you again; a skipped one does. Every outcome is logged for later
  review.
- **Settings > Lecture questions:** Pause for questions (on by default), the
  grading model and its thinking effort (Sonnet at low effort by default; a
  change applies to the next answer, even mid-lecture), the question model and
  its effort (Opus at high effort by default; applies to questions written from
  then on), and a "Check Claude Code" button. Effort runs low, medium, high,
  extra high, and max: more effort is more careful but slower. Q turns questions
  on or off for the lecture on screen.
- **How Claude is reached:** through your installed Claude Code (`claude`),
  using your Claude login. No API key. If Claude Code is missing, signed out,
  or fails, the lecture plays without questions and the button says why.
- **What leaves your Mac:** the lecture's transcript, title, slide-change
  times, and its slide text when Lectern knows the deck (to write questions),
  and each answer with the question and the transcript part it covers (to
  grade it). They go to Anthropic. Nothing else does: no video, audio, names,
  or sign-ins.

## Your class library on GitHub

Lectern keeps everything for each class organized, and mirrors it to a
**private** GitHub repository, `lectern-library`, so an AI chat (for example
claude.ai with GitHub connected) can use it as context. Ask things like "when
did they explain B+ tree insertion?" or "summarize lecture 7 with the
slides".

What's in it, per term and course:

- one file per lecture and per discussion (your section only): date, topic,
  instructor, which slides go with it, then the timestamped transcript,
- the slides, plus their text,
- readings and notes,
- the course vocabulary used to clean transcripts,
- an index page per course listing every lecture with its date and topic.

What's not in it: video and audio (too big), temporary transcripts (only
final transcripts are published).

Your existing material in the old `lecture-transcripts` repository gets
moved into this layout once, and the old repository is then archived.

## Video, audio, and your disk

- **Video is streamed** from Leccap's storage and never saved by default. An
  optional download (for offline viewing) comes later.
- **Audio** is downloaded once per lecture and compressed (about 15–20 MB
  each) for the temporary transcript. It's kept locally but isn't important;
  losing it costs nothing.
- **Transcripts and slides** are on your Mac and in `lectern-library`.

Total local space: a few GB per semester.

## What Lectern deliberately doesn't do

- No Windows, iPhone, iPad, or web version. Mac only.
- No notes, summaries, flashcards, or in-app search. AI chats over
  `lectern-library` cover those.
- No cloud transcription. The only Claude calls are the lecture questions,
  and Pause for questions turns them off.
- No storing videos by default, and no Google Drive storage for lectures.
- No sharing. The library and everything in it are for your personal study.

## Later (after the first version)

- **Export for VLC/IINA:** one file with the video, the cleaned captions, and
  chapters per slide.
- **Offline downloads** of a lecture or a whole course.
- **Interface improvements:** course colours, vim keys, "play next
  unwatched", and more. The list is in [UI_BACKLOG.md](UI_BACKLOG.md).

## Privacy and limits

- Your UMich and Google sign-ins stay inside Lectern. Passwords are never
  stored, and login tokens are kept in a file only your
  Mac account can read.
- Lecture material stays private: on your Mac and in a private GitHub repo.
  The exception is lecture questions: transcript excerpts and your answers go
  to Anthropic through your Claude Code login while they're on.
- Lectern depends on how Leccap, Canvas, and Google Drive work today. If UMich
  changes Leccap (for example requiring login for the video files), parts of
  Lectern may need updating.
- Leccap is checked gently: a few requests per course a few times a day.

## Decisions log

| Topic | Decision |
| --- | --- |
| Platform | Mac only, native app (Swift/SwiftUI) |
| Finding lectures | Lectern signs in itself; courses from Canvas, recordings from Leccap; never open Leccap |
| Video | Streamed from Leccap; the camera and slides come from one video, the whiteboard from a separate image series |
| Player | Resizable, hideable, swappable panels; clickable transcript; captions (not built yet) |
| Layout memory | Panel layout saved per course; playback position saved per lecture; a layout you set beats Leccap's whiteboard default |
| Naming | Standard names from course, section, date; topics from slides when missing; junk hidden; renames stick |
| Discussion section | Asked at first launch (and when a course or section is new); changeable in Settings; only that section is shown and published |
| Transcripts | Leccap's transcript plus free cleanup; temporary local transcript (Parakeet) until Leccap's arrives, then replaced |
| AI and cloud | None for transcripts; lecture questions are the one exception, and can be turned off |
| Lecture questions | A free-response stop about every 5 minutes at a natural break; Opus writes them once per lecture (saved); Sonnet grades by default, changeable in Settings; reveal after 2 tries or skip; through the owner's Claude Code login |
| Slides | Google Drive sign-in inside Lectern, read only |
| Library | Organized locally and mirrored to private GitHub repo `lectern-library`; final transcripts, slides and slide text, readings, notes; your section only |
| Old repository | `lecture-transcripts` migrated, then archived |
| Audio backup | None needed |
| Not planned | Notes, summaries, flashcards, in-app search, Drive storage for video |
| Later | VLC export, offline downloads |
| Browser extension | Left as is; not part of Lectern's plans |
