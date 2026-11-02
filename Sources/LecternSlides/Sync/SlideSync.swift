import Foundation

/// Syncs one course's Drive slide folder: downloads new or changed decks, reads their text, maps their names, and saves records.
public struct SlideSync: Sendable {
    private let drive: any DriveClient
    private let store: any SlideDeckStore
    private let converter: any PresentationConverter
    private let directory: URL

    /// Creates a sync that reads `drive`, saves records in `store`, and writes local copies into `directory`.
    public init(
        drive: any DriveClient,
        store: any SlideDeckStore,
        converter: any PresentationConverter,
        directory: URL
    ) {
        self.drive = drive
        self.store = store
        self.converter = converter
        self.directory = directory
    }

    /// Syncs one Drive folder. A file that fails is reported and retried next time; only folder-level failures throw.
    public func sync(folderID: String) async throws -> SlideSyncReport {
        let files: [DriveFile]
        do {
            files = try await drive.listFiles(inFolder: folderID).sorted { $0.name < $1.name }
        } catch {
            throw SlideSyncError.listingFailed
        }
        let saved: [SlideDeckRecord]
        do {
            saved = try await store.decks(inFolder: folderID)
        } catch {
            throw SlideSyncError.storeFailed
        }
        var records = Dictionary(saved.map { ($0.driveFileID, $0) }, uniquingKeysWith: { _, latest in latest })

        let work = FileManager.default.temporaryDirectory
            .appending(path: "lectern-slide-sync-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: work) }
        try prepare(work)
        try prepare(directory)

        var report = SlideSyncReport()
        var listedIDs = Set<String>()
        // Earlier records whose files moved to new paths, because their Drive file was renamed.
        var superseded: [SlideDeckRecord] = []
        for (index, file) in files.enumerated() {
            try Task.checkCancellation()
            listedIDs.insert(file.id)
            if let previous = records[file.id], isCurrent(previous, file) {
                continue
            }

            let taken = Set(records.values.filter { $0.driveFileID != file.id }.map(\.stem))
            do {
                let record = try await process(file, index: index, work: work, taken: taken)
                if let previous = records[file.id], previous.pdfPath != record.pdfPath || previous.textPath != record.textPath {
                    superseded.append(previous)
                }
                records[file.id] = record
                report.changedDecks.append(record)
            } catch {
                report.issues.append(SlideSyncIssue(fileName: file.name, error: error))
            }
        }

        // Records for files that left Drive stay, so their local copies are never deleted.
        report.removedFromDrive = records.values
            .filter { !listedIDs.contains($0.driveFileID) }
            .sorted { $0.fileName < $1.fileName }
        report.needsReview = records.values
            .filter { listedIDs.contains($0.driveFileID) && $0.nameIssue != nil }
            .sorted { $0.fileName < $1.fileName }

        if !report.changedDecks.isEmpty {
            do {
                try await store.saveDecks(records.values.sorted { $0.fileName < $1.fileName }, inFolder: folderID)
            } catch {
                throw SlideSyncError.storeFailed
            }
            // Old copies go only after the new records are saved, so a failed save leaves every file the records point to.
            removeSuperseded(superseded, keeping: records.values)
        }
        return report
    }

    /// Removes the old copies of renamed decks. A path that any saved record still uses is kept, and a failed removal is ignored.
    private func removeSuperseded(_ previous: [SlideDeckRecord], keeping saved: some Sequence<SlideDeckRecord>) {
        let inUse = Set(saved.flatMap { [$0.pdfPath, $0.textPath] })
        for record in previous {
            for path in [record.pdfPath, record.textPath] where !inUse.contains(path) {
                try? FileManager.default.removeItem(atPath: path)
            }
        }
    }

    /// True when the stored copy matches the Drive file's name and modified time and its PDF is still on disk.
    private func isCurrent(_ record: SlideDeckRecord, _ file: DriveFile) -> Bool {
        record.fileName == file.name
            && record.modifiedTime == file.modifiedTime
            && FileManager.default.fileExists(atPath: record.pdfPath)
    }

    /// Downloads, converts, and reads one file, then writes its local copies. Throws before anything is recorded.
    private func process(
        _ file: DriveFile,
        index: Int,
        work: URL,
        taken: Set<String>
    ) async throws(SlideSyncError) -> SlideDeckRecord {
        let kind = DeckFileKind(file)
        if kind == .unsupported {
            throw .unsupportedType
        }
        // Checked before downloading, so a PowerPoint file waits for LibreOffice instead of being fetched twice.
        if kind == .powerPoint && !converter.isAvailable {
            throw .converterMissing
        }

        let folder = work.appending(path: String(index), directoryHint: .isDirectory)
        try prepare(folder)
        let source = folder.appending(path: kind == .powerPoint ? "deck.pptx" : "deck.pdf")
        do {
            try await drive.download(file, to: source)
        } catch {
            throw .downloadFailed
        }

        var pdf = source
        if kind == .powerPoint {
            do {
                pdf = try await converter.convertToPDF(source, in: folder)
            } catch let error as SlideSyncError {
                throw error
            } catch {
                throw .conversionFailed
            }
        }

        let text: SlideText
        do {
            text = try SlideTextExtractor.extract(from: pdf)
        } catch SlideTextError.locked(_) {
            throw .lockedPDF
        } catch {
            throw .unreadablePDF
        }

        let mapping = DeckFileName.map(file.name, title: text.title)
        let stem = Self.uniqueStem(mapping.stem, avoiding: taken)
        let pdfURL = directory.appending(path: "\(stem).pdf")
        let textURL = directory.appending(path: "\(stem).md")
        try place(pdf, at: pdfURL)
        do {
            try text.markdown.write(to: textURL, atomically: true, encoding: .utf8)
        } catch {
            throw .storageFailed
        }

        return SlideDeckRecord(
            driveFileID: file.id,
            fileName: file.name,
            modifiedTime: file.modifiedTime,
            stem: stem,
            lectures: mapping.lectures,
            discussion: mapping.discussion,
            topic: text.title,
            pdfPath: pdfURL.path(percentEncoded: false),
            textPath: textURL.path(percentEncoded: false),
            nameIssue: mapping.issue
        )
    }

    /// `base`, or `base-2`, `base-3`, and so on, when another deck already uses it, so no local copy is overwritten.
    private static func uniqueStem(_ base: String, avoiding taken: Set<String>) -> String {
        var stem = base
        var number = 2
        while taken.contains(stem) {
            stem = "\(base)-\(number)"
            number += 1
        }
        return stem
    }

    /// Creates `folder` and any missing parents.
    private func prepare(_ folder: URL) throws(SlideSyncError) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw .storageFailed
        }
    }

    /// Moves `source` to `destination`, replacing an older copy there.
    private func place(_ source: URL, at destination: URL) throws(SlideSyncError) {
        do {
            if FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) {
                _ = try FileManager.default.replaceItemAt(destination, withItemAt: source)
            } else {
                try FileManager.default.moveItem(at: source, to: destination)
            }
        } catch {
            throw .storageFailed
        }
    }
}
