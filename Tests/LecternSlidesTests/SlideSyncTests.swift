import Foundation
import Testing
@testable import LecternSlides

@Suite("Slide sync")
struct SlideSyncTests {
    private let folder = "eecs484-slides"
    private let pdfType = "application/pdf"
    private let slidesType = "application/vnd.google-apps.presentation"
    private let pptxType = "application/vnd.openxmlformats-officedocument.presentationml.presentation"

    @Test func newDecksAreDownloadedConvertedAndRecorded() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        let ra = DriveFile(id: "ra", name: "lec06-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1))
        let intro = DriveFile(id: "intro", name: "lec01-intro", mimeType: slidesType, modifiedTime: detroitDate(2026, 8, 25))
        await drive.setFolder(folder, files: [ra, intro])
        await drive.setContent("ra", from: slideFixture("deck-three-slides.pdf"))
        await drive.setContent("intro", from: slideFixture("deck-three-slides.pdf"))
        let sync = makeSync(drive, store, root: root)

        let report = try await sync.sync(folderID: folder)

        #expect(report.issues.isEmpty)
        #expect(report.changedDecks.map(\.stem) == ["01-intro", "06-relational-algebra"])
        let saved = try await store.decks(inFolder: folder)
        #expect(Set(saved.map(\.stem)) == ["01-intro", "06-relational-algebra"])
        let deck = try #require(saved.first { $0.driveFileID == "ra" })
        #expect(deck.lectures == 6...6)
        #expect(deck.topic == "Relational Algebra")
        #expect(deck.nameIssue == nil)
        #expect(deck.lectureDeck?.pdfPath == deck.pdfPath)
        #expect(FileManager.default.fileExists(atPath: deck.pdfPath))
        let markdown = try String(contentsOfFile: deck.textPath, encoding: .utf8)
        #expect(markdown.hasPrefix("## Slide 1\n\nRelational Algebra\n"))
    }

    @Test func unchangedFilesAreNotDownloadedAgain() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setFolder(folder, files: [
            DriveFile(id: "ra", name: "lec06-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
        ])
        await drive.setContent("ra", from: slideFixture("deck-three-slides.pdf"))
        let sync = makeSync(drive, store, root: root)
        _ = try await sync.sync(folderID: folder)

        let second = try await sync.sync(folderID: folder)

        #expect(second.changedDecks.isEmpty)
        #expect(second.issues.isEmpty)
        let downloads = await drive.downloads
        #expect(downloads["ra"] == 1)
        let saveCount = await store.saveCount
        #expect(saveCount == 1)
    }

    @Test func modifiedAndRenamedFilesAreDownloadedAgain() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setContent("ra", from: slideFixture("deck-three-slides.pdf"))
        let sync = makeSync(drive, store, root: root)
        await drive.setFolder(folder, files: [
            DriveFile(id: "ra", name: "lec06-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
        ])
        _ = try await sync.sync(folderID: folder)

        await drive.setFolder(folder, files: [
            DriveFile(id: "ra", name: "lec06-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 8)),
        ])
        let edited = try await sync.sync(folderID: folder)
        #expect(edited.changedDecks.map(\.driveFileID) == ["ra"])
        #expect(edited.changedDecks.first?.modifiedTime == detroitDate(2026, 9, 8))

        // A rename can leave modifiedTime alone, so the name is compared too.
        await drive.setFolder(folder, files: [
            DriveFile(id: "ra", name: "Lec 06 RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 8)),
        ])
        let renamed = try await sync.sync(folderID: folder)
        #expect(renamed.changedDecks.map(\.fileName) == ["Lec 06 RA.pdf"])
        #expect(renamed.changedDecks.first?.stem == "06-relational-algebra")
        let downloads = await drive.downloads
        #expect(downloads["ra"] == 3)
        let saved = try await store.decks(inFolder: folder)
        #expect(saved.count == 1)
        let deck = try #require(saved.first)
        #expect(FileManager.default.fileExists(atPath: deck.pdfPath))
    }

    @Test func failedDownloadDoesNotStopOthersAndIsRetried() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setFolder(folder, files: [
            DriveFile(id: "ra", name: "lec06-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
            DriveFile(id: "intro", name: "lec01-intro.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 8, 25)),
        ])
        await drive.setContent("ra", from: slideFixture("deck-three-slides.pdf"))
        await drive.setContent("intro", from: slideFixture("deck-three-slides.pdf"))
        await drive.setDownloadFails("intro", true)
        let sync = makeSync(drive, store, root: root)

        let first = try await sync.sync(folderID: folder)

        #expect(first.changedDecks.map(\.driveFileID) == ["ra"])
        #expect(first.issues == [SlideSyncIssue(fileName: "lec01-intro.pdf", error: .downloadFailed)])
        // The error's text must not carry the URL or token the fake put in its description.
        let issueText = first.issues.map { $0.error.localizedDescription }.joined()
        #expect(!issueText.contains("token") && !issueText.contains("http"))
        let afterFailure = try await store.decks(inFolder: folder)
        #expect(afterFailure.map(\.driveFileID) == ["ra"])

        await drive.setDownloadFails("intro", false)
        let second = try await sync.sync(folderID: folder)

        #expect(second.changedDecks.map(\.driveFileID) == ["intro"])
        #expect(second.issues.isEmpty)
        let afterRetry = try await store.decks(inFolder: folder)
        #expect(Set(afterRetry.map(\.driveFileID)) == ["ra", "intro"])
    }

    @Test func powerPointWaitsForLibreOfficeAndIsConvertedLater() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setFolder(folder, files: [
            DriveFile(id: "intro", name: "lec03-intro.pptx", mimeType: pptxType, modifiedTime: detroitDate(2026, 9, 1)),
        ])
        await drive.setContent("intro", from: slideFixture("deck-three-slides.pdf"))

        let withoutLibreOffice = makeSync(drive, store, root: root, converter: FakeConverter(isAvailable: false, output: nil))
        let first = try await withoutLibreOffice.sync(folderID: folder)

        #expect(first.issues == [SlideSyncIssue(fileName: "lec03-intro.pptx", error: .converterMissing)])
        #expect(first.changedDecks.isEmpty)
        let afterFirst = try await store.decks(inFolder: folder)
        #expect(afterFirst.isEmpty)
        // Not fetched while LibreOffice is missing, so the next sync fetches it once.
        let downloads = await drive.downloads
        #expect(downloads["intro"] == nil)

        let withLibreOffice = makeSync(
            drive, store, root: root,
            converter: FakeConverter(isAvailable: true, output: slideFixture("deck-three-slides.pdf"))
        )
        let second = try await withLibreOffice.sync(folderID: folder)

        #expect(second.issues.isEmpty)
        #expect(second.changedDecks.map(\.stem) == ["03-intro"])
        let deck = try #require(second.changedDecks.first)
        #expect(FileManager.default.fileExists(atPath: deck.pdfPath))
    }

    @Test func failedConversionIsReportedAndNotRecorded() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setFolder(folder, files: [
            DriveFile(id: "intro", name: "lec03-intro.pptx", mimeType: pptxType, modifiedTime: detroitDate(2026, 9, 1)),
        ])
        await drive.setContent("intro", from: slideFixture("deck-three-slides.pdf"))
        let sync = makeSync(drive, store, root: root, converter: FakeConverter(isAvailable: true, output: nil))

        let report = try await sync.sync(folderID: folder)

        #expect(report.issues == [SlideSyncIssue(fileName: "lec03-intro.pptx", error: .conversionFailed)])
        #expect(report.changedDecks.isEmpty)
        let saved = try await store.decks(inFolder: folder)
        #expect(saved.isEmpty)
    }

    @Test func unreadableAndLockedPDFsAreReported() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        let notPDF = root.appending(path: "not-a-pdf.txt")
        try "This is not a PDF.".write(to: notPDF, atomically: true, encoding: .utf8)
        await drive.setFolder(folder, files: [
            DriveFile(id: "broken", name: "lec02-broken.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
            DriveFile(id: "locked", name: "lec04-locked.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
        ])
        await drive.setContent("broken", from: notPDF)
        await drive.setContent("locked", from: slideFixture("deck-locked.pdf"))
        let sync = makeSync(drive, store, root: root)

        let report = try await sync.sync(folderID: folder)

        #expect(report.issues == [
            SlideSyncIssue(fileName: "lec02-broken.pdf", error: .unreadablePDF),
            SlideSyncIssue(fileName: "lec04-locked.pdf", error: .lockedPDF),
        ])
        #expect(report.changedDecks.isEmpty)
        let saved = try await store.decks(inFolder: folder)
        #expect(saved.isEmpty)
    }

    @Test func unsupportedFilesAreReportedWithoutDownloading() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setFolder(folder, files: [
            DriveFile(id: "keynote", name: "Notes.key", mimeType: "application/x-iwork-keynote-sffkey", modifiedTime: detroitDate(2026, 9, 1)),
            DriveFile(id: "subfolder", name: "Unit 1", mimeType: "application/vnd.google-apps.folder", modifiedTime: detroitDate(2026, 9, 1)),
        ])
        let sync = makeSync(drive, store, root: root)

        let report = try await sync.sync(folderID: folder)

        #expect(report.issues == [
            SlideSyncIssue(fileName: "Notes.key", error: .unsupportedType),
            SlideSyncIssue(fileName: "Unit 1", error: .unsupportedType),
        ])
        let downloads = await drive.downloads
        #expect(downloads.isEmpty)
    }

    @Test func removedFilesAreReportedAndTheirCopiesKept() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        let ra = DriveFile(id: "ra", name: "lec06-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1))
        let intro = DriveFile(id: "intro", name: "lec01-intro.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 8, 25))
        await drive.setFolder(folder, files: [ra, intro])
        await drive.setContent("ra", from: slideFixture("deck-three-slides.pdf"))
        await drive.setContent("intro", from: slideFixture("deck-three-slides.pdf"))
        let sync = makeSync(drive, store, root: root)
        _ = try await sync.sync(folderID: folder)

        await drive.setFolder(folder, files: [ra])
        let second = try await sync.sync(folderID: folder)

        #expect(second.removedFromDrive.map(\.driveFileID) == ["intro"])
        #expect(second.changedDecks.isEmpty)
        let removed = try #require(second.removedFromDrive.first)
        #expect(FileManager.default.fileExists(atPath: removed.pdfPath))
        let saved = try await store.decks(inFolder: folder)
        #expect(saved.count == 2)
    }

    @Test func unmappedDecksAreKeptAndReported() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setFolder(folder, files: [
            DriveFile(id: "review", name: "midterm-review.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 10, 1)),
        ])
        await drive.setContent("review", from: slideFixture("deck-three-slides.pdf"))
        let sync = makeSync(drive, store, root: root)

        let report = try await sync.sync(folderID: folder)

        let deck = try #require(report.changedDecks.first)
        #expect(deck.stem == "midterm-review")
        #expect(deck.lectures == nil)
        #expect(deck.lectureDeck == nil)
        #expect(deck.nameIssue == .notMapped)
        #expect(report.needsReview == [deck])
        let saved = try await store.decks(inFolder: folder)
        #expect(saved == [deck])
    }

    @Test func gapsInNamesAreFlaggedForTheOwner() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setFolder(folder, files: [
            DriveFile(id: "three", name: "005-relational-algebra.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
            DriveFile(id: "blank", name: "lec06-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
        ])
        await drive.setContent("three", from: slideFixture("deck-three-slides.pdf"))
        await drive.setContent("blank", from: slideFixture("deck-blank-slides.pdf"))
        let sync = makeSync(drive, store, root: root)

        let report = try await sync.sync(folderID: folder)

        let ambiguous = try #require(report.changedDecks.first { $0.driveFileID == "three" })
        #expect(ambiguous.discussion == 5)
        #expect(ambiguous.nameIssue == .ambiguousNumber)
        // Slide 1 is blank, so RA can't be replaced by a title.
        let untitled = try #require(report.changedDecks.first { $0.driveFileID == "blank" })
        #expect(untitled.topic == nil)
        #expect(untitled.stem == "06-ra")
        #expect(untitled.nameIssue == .noTitle)
        #expect(Set(report.needsReview.map(\.driveFileID)) == ["three", "blank"])
    }

    @Test func spacedLectureNamesMapToLectures() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setFolder(folder, files: [
            DriveFile(id: "ra", name: "Lec 06 RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
        ])
        await drive.setContent("ra", from: slideFixture("deck-three-slides.pdf"))
        let sync = makeSync(drive, store, root: root)

        let report = try await sync.sync(folderID: folder)

        let deck = try #require(report.changedDecks.first)
        #expect(deck.lectures == 6...6)
        #expect(deck.stem == "06-relational-algebra")
        #expect(deck.nameIssue == nil)
    }

    @Test func sameStemsGetNumberSuffixesAndNeitherCopyIsOverwritten() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setFolder(folder, files: [
            DriveFile(id: "a", name: "lec06-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
            DriveFile(id: "b", name: "Lec 06 RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
        ])
        await drive.setContent("a", from: slideFixture("deck-three-slides.pdf"))
        await drive.setContent("b", from: slideFixture("deck-three-slides.pdf"))
        let sync = makeSync(drive, store, root: root)

        let report = try await sync.sync(folderID: folder)

        #expect(Set(report.changedDecks.map(\.stem)) == ["06-relational-algebra", "06-relational-algebra-2"])
        #expect(Set(report.changedDecks.map(\.pdfPath)).count == 2)
        #expect(report.changedDecks.allSatisfy { FileManager.default.fileExists(atPath: $0.pdfPath) })
    }

    @Test func listingFailureThrowsWithoutURLOrToken() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setListingFails(true)
        let sync = makeSync(drive, store, root: root)

        do {
            _ = try await sync.sync(folderID: folder)
            Issue.record("A folder that can't be listed should throw")
        } catch {
            #expect(error as? SlideSyncError == .listingFailed)
            #expect(!"\(error)".contains("token") && !"\(error)".contains("http"))
            #expect(!error.localizedDescription.contains("token") && !error.localizedDescription.contains("http"))
        }
    }

    @Test func otherFoldersAreNotTouched() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        let other = SlideDeckRecord(
            driveFileID: "other-deck",
            fileName: "lec01-intro.pdf",
            modifiedTime: detroitDate(2026, 8, 25),
            stem: "01-intro",
            lectures: 1...1,
            discussion: nil,
            topic: nil,
            pdfPath: root.appending(path: "01-intro.pdf").path(percentEncoded: false),
            textPath: root.appending(path: "01-intro.md").path(percentEncoded: false),
            nameIssue: nil
        )
        await store.seed([other], inFolder: "other-course")
        await drive.setFolder(folder, files: [])
        let sync = makeSync(drive, store, root: root)

        let report = try await sync.sync(folderID: folder)

        #expect(report.removedFromDrive.isEmpty)
        let otherSaved = try await store.decks(inFolder: "other-course")
        #expect(otherSaved == [other])
    }

    @Test func renamedDeckRemovesItsOldCopiesAndKeepsTheNewOnes() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setFolder(folder, files: [
            DriveFile(id: "ra", name: "lec06-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
        ])
        await drive.setContent("ra", from: slideFixture("deck-three-slides.pdf"))
        let sync = makeSync(drive, store, root: root)
        let firstReport = try await sync.sync(folderID: folder)
        let first = try #require(firstReport.changedDecks.first)

        await drive.setFolder(folder, files: [
            DriveFile(id: "ra", name: "lec07-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 8)),
        ])
        let renamed = try await sync.sync(folderID: folder)

        #expect(renamed.issues.isEmpty)
        #expect(renamed.removedFromDrive.isEmpty)
        let deck = try #require(renamed.changedDecks.first)
        #expect(deck.stem == "07-relational-algebra")
        #expect(FileManager.default.fileExists(atPath: deck.pdfPath))
        #expect(FileManager.default.fileExists(atPath: deck.textPath))
        #expect(!FileManager.default.fileExists(atPath: first.pdfPath))
        #expect(!FileManager.default.fileExists(atPath: first.textPath))
        let saved = try await store.decks(inFolder: folder)
        #expect(saved == [deck])
    }

    @Test func failedDownloadOfARenamedDeckKeepsTheOldCopies() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setFolder(folder, files: [
            DriveFile(id: "ra", name: "lec06-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
        ])
        await drive.setContent("ra", from: slideFixture("deck-three-slides.pdf"))
        let sync = makeSync(drive, store, root: root)
        let firstReport = try await sync.sync(folderID: folder)
        let first = try #require(firstReport.changedDecks.first)

        await drive.setFolder(folder, files: [
            DriveFile(id: "ra", name: "lec07-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 8)),
        ])
        await drive.setDownloadFails("ra", true)
        let failed = try await sync.sync(folderID: folder)

        #expect(failed.changedDecks.isEmpty)
        #expect(failed.issues == [SlideSyncIssue(fileName: "lec07-RA.pdf", error: .downloadFailed)])
        #expect(FileManager.default.fileExists(atPath: first.pdfPath))
        #expect(FileManager.default.fileExists(atPath: first.textPath))
        let saved = try await store.decks(inFolder: folder)
        #expect(saved == [first])
    }

    @Test func oldCopiesStayWhenTheRecordsCannotBeSavedAndGoOnTheRetry() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setFolder(folder, files: [
            DriveFile(id: "ra", name: "lec06-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
        ])
        await drive.setContent("ra", from: slideFixture("deck-three-slides.pdf"))
        let sync = makeSync(drive, store, root: root)
        let firstReport = try await sync.sync(folderID: folder)
        let first = try #require(firstReport.changedDecks.first)

        await drive.setFolder(folder, files: [
            DriveFile(id: "ra", name: "lec07-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 8)),
        ])
        await store.setSaveFails(true)
        await #expect(throws: SlideSyncError.storeFailed) {
            _ = try await sync.sync(folderID: folder)
        }
        #expect(FileManager.default.fileExists(atPath: first.pdfPath))
        #expect(FileManager.default.fileExists(atPath: first.textPath))
        let unsaved = try await store.decks(inFolder: folder)
        #expect(unsaved == [first])

        await store.setSaveFails(false)
        let retried = try await sync.sync(folderID: folder)

        #expect(retried.issues.isEmpty)
        let deck = try #require(retried.changedDecks.first)
        #expect(FileManager.default.fileExists(atPath: deck.pdfPath))
        #expect(!FileManager.default.fileExists(atPath: first.pdfPath))
        #expect(!FileManager.default.fileExists(atPath: first.textPath))
    }

    @Test func renamingOneDeckLeavesASimilarlyNamedDeckUntouched() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        // Both names map to the same lecture, so the second deck gets a number suffix.
        await drive.setFolder(folder, files: [
            DriveFile(id: "a", name: "lec06-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
            DriveFile(id: "b", name: "Lec 06 RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
        ])
        await drive.setContent("a", from: slideFixture("deck-three-slides.pdf"))
        await drive.setContent("b", from: slideFixture("deck-three-slides.pdf"))
        let sync = makeSync(drive, store, root: root)
        _ = try await sync.sync(folderID: folder)
        let before = try await store.decks(inFolder: folder)
        let renamedBefore = try #require(before.first { $0.driveFileID == "a" })
        let otherBefore = try #require(before.first { $0.driveFileID == "b" })

        await drive.setFolder(folder, files: [
            DriveFile(id: "a", name: "lec07-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 8)),
            DriveFile(id: "b", name: "Lec 06 RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
        ])
        let report = try await sync.sync(folderID: folder)

        #expect(report.issues.isEmpty)
        #expect(report.changedDecks.map(\.driveFileID) == ["a"])
        #expect(!FileManager.default.fileExists(atPath: renamedBefore.pdfPath))
        #expect(!FileManager.default.fileExists(atPath: renamedBefore.textPath))
        #expect(FileManager.default.fileExists(atPath: otherBefore.pdfPath))
        #expect(FileManager.default.fileExists(atPath: otherBefore.textPath))
        let downloads = await drive.downloads
        #expect(downloads["b"] == 1)
        let after = try await store.decks(inFolder: folder)
        #expect(after.first { $0.driveFileID == "b" } == otherBefore)
    }

    @Test func newDeckThatTakesARenamedDecksOldNameKeepsItsCopies() async throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let drive = FakeDriveClient()
        let store = FakeDeckStore()
        await drive.setFolder(folder, files: [
            DriveFile(id: "a", name: "lec06-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 1)),
        ])
        await drive.setContent("a", from: slideFixture("deck-three-slides.pdf"))
        await drive.setContent("b", from: slideFixture("deck-three-slides.pdf"))
        let sync = makeSync(drive, store, root: root)
        let firstReport = try await sync.sync(folderID: folder)
        let oldA = try #require(firstReport.changedDecks.first)

        // "a" moves to lecture 7 and frees 06-relational-algebra, which the new deck "b" then takes.
        await drive.setFolder(folder, files: [
            DriveFile(id: "a", name: "Lec 07 RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 8)),
            DriveFile(id: "b", name: "lec06-RA.pdf", mimeType: pdfType, modifiedTime: detroitDate(2026, 9, 8)),
        ])
        let report = try await sync.sync(folderID: folder)

        #expect(report.issues.isEmpty)
        let newB = try #require(report.changedDecks.first { $0.driveFileID == "b" })
        #expect(newB.pdfPath == oldA.pdfPath)
        #expect(FileManager.default.fileExists(atPath: newB.pdfPath))
        #expect(FileManager.default.fileExists(atPath: newB.textPath))
        let newA = try #require(report.changedDecks.first { $0.driveFileID == "a" })
        #expect(newA.stem == "07-relational-algebra")
        #expect(FileManager.default.fileExists(atPath: newA.pdfPath))
    }

    @Test func missingLibreOfficeIsReportedByTheRealConverter() async {
        let converter = LibreOfficeConverter(executable: nil)
        #expect(!converter.isAvailable)
        await #expect(throws: SlideSyncError.converterMissing) {
            try await converter.convertToPDF(slideFixture("deck-three-slides.pdf"), in: FileManager.default.temporaryDirectory)
        }
    }

    @Test func recordsRoundTripThroughJSON() throws {
        let record = SlideDeckRecord(
            driveFileID: "ra",
            fileName: "lec06-RA.pdf",
            modifiedTime: detroitDate(2026, 9, 1),
            stem: "06-ra",
            lectures: 6...6,
            discussion: nil,
            topic: nil,
            pdfPath: "/tmp/06-ra.pdf",
            textPath: "/tmp/06-ra.md",
            nameIssue: .noTitle
        )
        let data = try JSONEncoder().encode(record)
        #expect(try JSONDecoder().decode(SlideDeckRecord.self, from: data) == record)
    }

    /// A sync that reads the fake Drive and store and writes into a `Slides` folder under `root`.
    private func makeSync(
        _ drive: FakeDriveClient,
        _ store: FakeDeckStore,
        root: URL,
        converter: FakeConverter = FakeConverter(isAvailable: true, output: nil)
    ) -> SlideSync {
        SlideSync(drive: drive, store: store, converter: converter, directory: root.appending(path: "Slides"))
    }
}
