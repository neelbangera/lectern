# Sync

Syncs one course's Drive slide folder into local decks: diffs by file id and
`modifiedTime`, downloads new or changed files, converts PowerPoint, reads the
text (T-12), maps names (T-06), and saves deck records. Plan:
[IMPLEMENTATION_PLAN.md §8](../../../docs/IMPLEMENTATION_PLAN.md).

The sync logic never calls Google or `LecternTranscripts`. Drive, the deck store,
and the converter are injected, so tests use fakes. Only `LibreOfficeConverter`
runs an outside program (`soffice`), and no test runs it. `GoogleDriveClient` in
[../Google/](../Google/) implements `DriveClient`, and the app will implement `SlideDeckStore`.

| File | Holds |
| --- | --- |
| [DriveClient.swift](DriveClient.swift) | `DriveFile`, the `DriveClient` protocol (list a folder; download a file, with Google Slides exported to PDF), and `DeckFileKind` |
| [SlideDeckRecord.swift](SlideDeckRecord.swift) | `SlideDeckRecord` (kept for every Drive file, even one that maps to no lecture), `DeckNameIssue`, and the `SlideDeckStore` protocol |
| [PresentationConverter.swift](PresentationConverter.swift) | `PresentationConverter` and `LibreOfficeConverter` (headless `soffice` at its usual install paths, stopped after 5 minutes) |
| [DeckFileName.swift](DeckFileName.swift) | Maps a file name with T-06's `SlideDeckName`, joins `Lec 06` into `lec06`, and flags the gaps listed below |
| [SlideSync.swift](SlideSync.swift) | `SlideSync.sync(folderID:)`, the per-file steps, and the save |
| [SlideSyncReport.swift](SlideSyncReport.swift) | `SlideSyncReport` (changed, needs review, removed, issues), `SlideSyncIssue`, and `SlideSyncError` |

## Rules

- **Current:** a file is skipped when its name, `modifiedTime`, and local PDF
  match the stored record. Otherwise it is fetched again.
- **Failures:** a file that fails becomes an issue and is not recorded, so the
  next sync retries it. The other files still sync.
- **No LibreOffice:** a PowerPoint file is reported as `converterMissing` before
  download, so it is fetched once LibreOffice is installed.
- **Removed from Drive:** records for files that left Drive stay, are reported
  as `removedFromDrive`, and keep their copies on disk.
- **Renamed decks:** when a file's new name gives a different stem, its old
  `.pdf` and `.md` are removed only after the new records are saved. The removal
  is keyed to the same Drive file id, skips any path that a saved record still
  uses (so another deck's copy is never removed), and ignores errors. A failed
  download or a failed save leaves the old copies in place.
- **Local names:** `<stem>.pdf` and `<stem>.md` in the directory the caller
  passes. A second deck with the same stem gets `-2`, `-3`, and so on.
- **Hand-off:** vocabulary refresh and topic fill-in aren't called here. The
  caller runs them when `changedDecks` isn't empty.
- **One sync at a time** per course directory.
- **Errors:** every error has fixed text (`SlideSyncError`), so no URL or token
  from Drive or the network reaches a job's error text.

## T-06 gaps and how sync handles them

| Gap | Handling |
| --- | --- |
| `Lec 06 RA.pdf` isn't recognized (T-06 splits on spaces) | Joined to `lec06 RA.pdf` before T-06 runs. T-06 is unchanged |
| `005-…` without `lec` reads as discussion 5 | Kept, with `ambiguousNumber` for the owner to check |
| Slide 1 is blank, so an abbreviated topic has no title | Kept, with `noTitle` |
| No lecture or discussion number (`midterm-review.pdf`) | Kept, with `notMapped` |

`SlideDeck` in `LecternCore` covers only lecture decks, so `SlideDeckRecord.lectureDeck`
is nil for discussion and unmapped decks. Those stay in the store.
