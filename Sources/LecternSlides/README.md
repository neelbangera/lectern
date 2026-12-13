# LecternSlides

Gets each course's slides from the instructor's Google Drive folder and turns
them into files Lectern and AI chats can use. Plan: IMPLEMENTATION_PLAN.md
§8.

## Owns

- **Google sign-in:** OAuth 2.0 with PKCE through `ASWebAuthenticationSession`.
  Read-only Drive scope. Tokens in a private file
  (`credentials/google-drive.json`). Handles re-sign-in if Google
  expires access. Code is in [Google/](Google/).
- **Folder sync:** per course, list the chosen Drive folder, compare
  `modifiedTime` with what's stored, download new or changed files. Google
  Slides are exported as PDF; PowerPoint files are converted with LibreOffice
  when available. Code is in [Sync/](Sync/), with the Drive client and deck
  store as protocols the app fills in.
- **Text extraction:** PDFKit → Markdown with `## Slide N` per page, plus the
  first slide's title line. Code is in [TextExtraction/](TextExtraction/).
- **Naming:** instructor names (`lec06-RA.pdf`, `lec07-lec8-SQL.pdf`) →
  standard names and lecture ranges (`06-relational-algebra.pdf`,
  `07-08-sql.pdf`), using rules from `LecternCore`. The owner can fix a
  mapping.
- **Hand-off:** new decks trigger a vocabulary refresh
  (`LecternTranscripts`), topic fill-in for "Untitled" lectures, and a
  publish to `lectern-library`.

## Replaces

Meant to replace the daily `drive_sync.py` routine that feeds
`lecture-transcripts`, once the real sync has run on DEMO 301 (manual check 3 in
`docs/ORCHESTRATION.md`).

## Setup

Needs a free Google Cloud project with the Drive API and an OAuth client.
Steps are in `docs/SETUP.md`.
