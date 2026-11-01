# Sources

The Lectern macOS app, as Swift package targets (one folder per target,
declared in `../Package.swift`). Each target has only a placeholder file so
far; see [../docs/IMPLEMENTATION_PLAN.md](../docs/IMPLEMENTATION_PLAN.md) and
[../docs/ORCHESTRATION.md](../docs/ORCHESTRATION.md).

| Target | Job | Depends on |
| --- | --- | --- |
| [LecternApp](LecternApp/) | SwiftUI app: windows, onboarding, settings | all others |
| [LecternCore](LecternCore/) | Models and rules (naming, sections, junk). No I/O | nothing |
| [LecternLeccap](LecternLeccap/) | UMich sign-in session, Canvas and Leccap clients | Core |
| [LecternPlayer](LecternPlayer/) | Video panels, whiteboard, transcript, captions | Core |
| [LecternWorker](LecternWorker/) | Durable job queue and scheduler | Core, Library |
| [LecternTranscripts](LecternTranscripts/) | Transcript cleanup, vocabulary, Parakeet helper runner | Core |
| [LecternSlides](LecternSlides/) | Google Drive sign-in, slide sync, PDF text | Core |
| [LecternLibrary](LecternLibrary/) | Local database and the `lectern-library` git mirror | Core |

Rules for every target:

- Only `LecternApp` imports SwiftUI. Other targets stay testable without UI.
- `LecternCore` has no networking, files, or databases.
- No media, recording URLs, site keys, cookies, tokens, or transcript text
  in logs or in git.
- No Claude or cloud calls.
