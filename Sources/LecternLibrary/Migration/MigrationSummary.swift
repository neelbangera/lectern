import Foundation

extension MigrationPlan {
    /// Dry-run report: each course with counts, then every item with its source and new path, and the reasons for anything that isn't ready.
    public var summary: String {
        var lines = [
            "Lectern library migration · dry run · nothing is written",
            "Read only: \(legacyRoot)",
        ]
        for migration in courses {
            lines += section(for: migration)
        }
        let outside = items.filter { $0.course.isEmpty }
        if !outside.isEmpty {
            lines += ["", "Outside the course folders (not migrated)"]
            lines += outside.flatMap(Self.itemLines)
        }

        let generatedText = files.filter { if case .text = $0.content { true } else { false } }.count
        let copies = files.filter { if case .copy = $0.content { true } else { false } }.count
        let slideTexts = files.filter { if case .slideText = $0.content { true } else { false } }.count
        let indexes = files.map(\.path).filter { $0 == LibraryPath.rootIndex || $0.hasSuffix("/README.md") }
        lines += [
            "",
            "All courses: \(items.count) items: \(count(items, .ready)) ready, \(count(items, .ambiguous)) ambiguous, \(count(items, .unmatched)) unmatched, \(count(items, .skipped)) skipped",
            "Planned files: \(files.count): \(generatedText) generated text (transcripts and indexes), \(copies) copies, \(slideTexts) slide texts (made only when the write step gets an extractor)",
            "Indexes: " + indexes.joined(separator: ", "),
        ]
        return lines.joined(separator: "\n")
    }

    /// Header, counts, and item lines for one course.
    private func section(for migration: MigrationCourse) -> [String] {
        let course = migration.course
        let mine = items.filter { $0.course == course.code }
        let choice = switch course.discussionChoice {
        case .all: "all"
        case .none: "none"
        case .section(let number): "section \(number)"
        }
        let timed = mine.filter { ($0.kind == .lecture || $0.kind == .discussion) && $0.destination != nil }.count
        var lines = [
            "",
            "\(course.code) · \(course.term) · folder \(migration.folder) · discussions: \(choice)",
            "  \(mine.count) items: \(count(mine, .ready)) ready, \(count(mine, .ambiguous)) ambiguous, \(count(mine, .unmatched)) unmatched, \(count(mine, .skipped)) skipped",
            "  " + MigrationKind.allCases.filter { $0 != .other }.map { kind in
                "\(kind.label) \(mine.filter { $0.kind == kind && $0.destination != nil }.count)"
            }.joined(separator: " · "),
            "  durations are approximate (last caption time) for \(timed) migrated transcripts",
            "",
        ]
        lines += mine.flatMap(Self.itemLines)
        return lines
    }

    /// One line per item with its status, sources, and new path, then the reason on its own line when there is one.
    private static func itemLines(_ item: MigrationItem) -> [String] {
        let tag: String
        var reason: String?
        switch item.status {
        case .ready:
            tag = "ready"
        case .ambiguous(let text):
            tag = "ambiguous"
            reason = text
        case .unmatched(let text):
            tag = "unmatched"
            reason = text
        case .skipped(let text):
            tag = "skipped"
            reason = text
        }
        var line = "  [\(tag)] \(item.kind.label): \(item.sources.joined(separator: " + "))"
        if let destination = item.destination {
            line += " -> \(destination)"
        }
        return [line] + (reason.map { ["      why: \($0)"] } ?? [])
    }

    /// How many items have the status `kind`, ignoring any reason text.
    private func count(_ items: [MigrationItem], _ kind: StatusKind) -> Int {
        items.filter { kind.matches($0.status) }.count
    }
}

/// A status without its reason, for counting.
private enum StatusKind {
    case ready, ambiguous, unmatched, skipped

    /// Whether `status` has this kind.
    func matches(_ status: MigrationStatus) -> Bool {
        switch (self, status) {
        case (.ready, .ready), (.ambiguous, .ambiguous), (.unmatched, .unmatched), (.skipped, .skipped):
            return true
        default:
            return false
        }
    }
}

extension MigrationKind {
    /// Words for the summary, such as `discussion slides`.
    var label: String {
        switch self {
        case .lecture: "lectures"
        case .discussion: "discussions"
        case .slides: "slides"
        case .discussionSlides: "discussion slides"
        case .reading: "readings"
        case .note: "notes"
        case .other: "other"
        }
    }
}
