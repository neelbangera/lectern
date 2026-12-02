# Models

Plain value types for courses, recordings, playback data, transcripts, and
slide decks. Each is `Codable`, `Sendable`, and `Hashable`, with a public
memberwise-style `init`. **Data only:** no parsing, naming rules, I/O, or
UI. Those belong in the other `LecternCore` files and in the other targets.
Plan: [IMPLEMENTATION_PLAN.md §3](../../../docs/IMPLEMENTATION_PLAN.md).

| File | Types |
| --- | --- |
| `Course.swift` | `Course`, `CourseSection`, `Weekday`, `ClockTime` |
| `DiscussionChoice.swift` | `DiscussionChoice` (`all`, `none`, `section`), stored as one string |
| `Recording.swift` | `Recording`, `RecordingKind`, `TranscriptState` |
| `Rect.swift` | `Rect` (pixels, with `normalized(in:)`), `Size` |
| `PlaybackInfo.swift` | `PlaybackInfo` (with `showWhiteboard`, which reads as true when an old cache row lacks it), `SlideTime`, `WhiteboardImage`, `Caption` |
| `TranscriptSegment.swift` | `TranscriptSegment`, `TranscriptSource` |
| `SlideDeck.swift` | `SlideDeck` |
| `Quiz.swift` | `QuizCheckpoint`, `LectureQuiz`, `QuizVerdict`, `QuizFeedback`, `QuizAttempt`, `QuizResult`, `QuizOutcome`, `QuizRequest`, the `QuizWriting` and `QuizGrading` protocols, and `quizExcerpt` |

Tests for these types are in [Tests/LecternCoreTests](../../../Tests/LecternCoreTests/):
JSON round trips for each type, and `Rect` normalization.
