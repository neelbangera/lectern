#!/usr/bin/env swift
import Foundation
import PDFKit

enum Mode: String {
    case recap
    case preToday = "pre-today"
}

struct Options {
    var slidesDir: String
    var outMarkdown: String?
    var outPDF: String?
    var mode: Mode = .recap
    var title: String = "Lecture Recap Compilation"
}

func usage() -> Never {
    fputs("""
    Usage: swift tools/compile-recap-slides.swift <slides-dir> [options]

    Options:
      --out-md <path>          Write compiled Markdown summary to <path>
      --out-pdf <path>         Write combined PDF of recap slides to <path>
      --mode <recap|pre-today> Slide selection mode (default: recap)
      --title <title>          Document title for Markdown header
    \n
    """, stderr)
    exit(1)
}

func parseArgs() -> Options {
    let args = Array(CommandLine.arguments.dropFirst())
    guard let first = args.first, !first.hasPrefix("--") else {
        usage()
    }
    var opts = Options(slidesDir: NSString(string: first).expandingTildeInPath)
    var i = 1
    while i < args.count {
        switch args[i] {
        case "--out-md":
            i += 1
            guard i < args.count else { usage() }
            opts.outMarkdown = NSString(string: args[i]).expandingTildeInPath
        case "--out-pdf":
            i += 1
            guard i < args.count else { usage() }
            opts.outPDF = NSString(string: args[i]).expandingTildeInPath
        case "--mode":
            i += 1
            guard i < args.count, let m = Mode(rawValue: args[i]) else { usage() }
            opts.mode = m
        case "--title":
            i += 1
            guard i < args.count else { usage() }
            opts.title = args[i]
        case "-h", "--help":
            usage()
        default:
            fputs("Unknown argument: \(args[i])\n", stderr)
            usage()
        }
        i += 1
    }
    return opts
}

func nonEmptyLines(_ text: String) -> [String] {
    text.components(separatedBy: .newlines)
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
}

func firstHeading(_ text: String) -> String {
    nonEmptyLines(text).first ?? ""
}

func isExplicitRecapTitle(_ title: String) -> Bool {
    let lower = title.lowercased()
    if lower.hasPrefix("last time") { return true }
    if lower.hasPrefix("our story so far") { return true }
    if lower.hasPrefix("taking stock") { return true }
    if lower.hasPrefix("so far:") || lower == "so far" { return true }
    if lower.hasPrefix("recap") || lower.contains("recap:") { return true }
    return false
}

func isTodayTitle(_ title: String) -> Bool {
    let lower = title.lowercased()
    return lower == "today"
        || lower.hasPrefix("today:")
        || lower.hasPrefix("today ")
        || lower.hasPrefix("remainder of today")
}

func normalizeForDedup(_ text: String) -> String {
    text.lowercased()
        .components(separatedBy: .whitespacesAndNewlines)
        .filter { !$0.isEmpty }
        .joined(separator: " ")
}

func selectRecapPages(in doc: PDFDocument, mode: Mode) -> [Int] {
    guard doc.pageCount > 1 else { return [] }

    var titles: [String] = []
    var normTexts: [String] = []
    for i in 0..<doc.pageCount {
        let raw = doc.page(at: i)?.string ?? ""
        titles.append(firstHeading(raw))
        normTexts.append(normalizeForDedup(raw))
    }

    var selected = Set<Int>()

    // Always find explicit recap slides (skipping cover page 0).
    var explicitIntro: [Int] = []
    for i in 1..<doc.pageCount {
        if isExplicitRecapTitle(titles[i]) {
            selected.insert(i)
            if i < 12 {
                explicitIntro.append(i)
            }
        }
    }

    // If an intro slide is sandwiched between two explicit recap slides (e.g. a diagram
    // or sub-slide between "Last Time: Part 1" and "Last Time: Part 2"), include it.
    if let first = explicitIntro.first, let last = explicitIntro.last, last - first <= 4 {
        for i in first...last {
            if !isTodayTitle(titles[i]) {
                selected.insert(i)
            }
        }
    }

    if mode == .preToday {
        if let todayIdx = (1..<min(doc.pageCount, 15)).first(where: { isTodayTitle(titles[$0]) }),
           todayIdx > 1 {
            for i in 1..<todayIdx {
                selected.insert(i)
            }
        }
    }

    let sorted = selected.sorted()

    // Drop earlier incremental-build frames when consecutive slides share the same title
    // and the earlier slide's text is a strict prefix of the next slide's text.
    var deduped: [Int] = []
    for idx in sorted {
        if let prev = deduped.last,
           prev + 1 == idx,
           !titles[prev].isEmpty,
           titles[prev] == titles[idx],
           !normTexts[prev].isEmpty,
           normTexts[idx].hasPrefix(normTexts[prev]),
           normTexts[idx].count > normTexts[prev].count {
            deduped.removeLast()
        }
        deduped.append(idx)
    }

    return deduped
}

func lectureTitle(fileName: String, doc: PDFDocument) -> String {
    let base = (fileName as NSString).deletingPathExtension
    let coverLines = nonEmptyLines(doc.page(at: 0)?.string ?? "")
    // Typical cover: ["EECS 491 Lecture 07", "Logical Clocks", ...]
    if coverLines.count >= 2 {
        let subtitle = coverLines[1]
        if subtitle.count <= 90, !subtitle.lowercased().contains("university of michigan") {
            return "\(base) — \(subtitle)"
        }
    }
    return base
}

func formatSlideMarkdown(pageNumber: Int, rawText: String) -> String {
    let lines = nonEmptyLines(rawText)
    guard !lines.isEmpty else {
        return "### Slide \(pageNumber)\n\n_Visual / diagram slide (no extractable text)._\n"
    }

    let heading = lines[0]
    let bodyLines = Array(lines.dropFirst())
    var out: [String] = ["### \(heading) _(slide \(pageNumber))_", ""]

    if bodyLines.isEmpty {
        out.append("_Visual / diagram slide._")
        out.append("")
        return out.joined(separator: "\n")
    }

    var currentIndent = 0
    let bulletMarkers: Set<String> = ["▪", "■", "▸", "•", "●", "◦", "○"]
    var mergedBodyLines: [String] = []
    var idx = 0
    while idx < bodyLines.count {
        let line = bodyLines[idx]
        if bulletMarkers.contains(line), idx + 1 < bodyLines.count {
            mergedBodyLines.append("\(line) \(bodyLines[idx + 1])")
            idx += 2
        } else {
            mergedBodyLines.append(line)
            idx += 1
        }
    }

    for line in mergedBodyLines {
        // Filter out bare page numbers at the bottom of slides
        if Int(line) != nil && line.count <= 3 { continue }

        if line.hasPrefix("▪") || line.hasPrefix("■") || line.hasPrefix("▸") {
            let content = line.dropFirst().trimmingCharacters(in: .whitespaces)
            out.append("- \(content)")
            currentIndent = 1
        } else if line.hasPrefix("•") || line.hasPrefix("●") {
            let content = line.dropFirst().trimmingCharacters(in: .whitespaces)
            out.append("  - \(content)")
            currentIndent = 2
        } else if line.hasPrefix("◦") || line.hasPrefix("○") || line.hasPrefix("– ") || line.hasPrefix("- ") {
            let content = line.dropFirst().trimmingCharacters(in: .whitespaces)
            out.append("    - \(content)")
            currentIndent = 3
        } else {
            // Continuation line or unbulleted diagram label
            if currentIndent == 0 {
                out.append("- \(line)")
            } else {
                let prefix = String(repeating: "  ", count: currentIndent)
                out.append("\(prefix)\(line)")
            }
        }
    }

    out.append("")
    return out.joined(separator: "\n")
}

func slugify(_ text: String) -> String {
    let lowered = text.lowercased()
    var result = ""
    var lastWasDash = false
    for scalar in lowered.unicodeScalars {
        if CharacterSet.alphanumerics.contains(scalar) {
            result.unicodeScalars.append(scalar)
            lastWasDash = false
        } else if scalar == " " || scalar == "-" || scalar == "_" {
            if !lastWasDash && !result.isEmpty {
                result.append("-")
                lastWasDash = true
            }
        }
    }
    while result.hasSuffix("-") { result.removeLast() }
    return result
}

func main() throws {
    let opts = parseArgs()
    let fm = FileManager.default

    let pdfFiles = try fm.contentsOfDirectory(atPath: opts.slidesDir)
        .filter { $0.lowercased().hasSuffix(".pdf") }
        .sorted { $0.localizedStandardCompare($1) == .orderedAscending }

    guard !pdfFiles.isEmpty else {
        fputs("No PDF files found in \(opts.slidesDir)\n", stderr)
        exit(1)
    }

    struct LectureRecap {
        let fileName: String
        let title: String
        let doc: PDFDocument
        let pageIndices: [Int]
    }

    var lectures: [LectureRecap] = []
    var totalSlides = 0

    for file in pdfFiles {
        let url = URL(fileURLWithPath: opts.slidesDir).appendingPathComponent(file)
        guard let doc = PDFDocument(url: url) else { continue }
        let pages = selectRecapPages(in: doc, mode: opts.mode)
        if !pages.isEmpty {
            lectures.append(LectureRecap(
                fileName: file,
                title: lectureTitle(fileName: file, doc: doc),
                doc: doc,
                pageIndices: pages
            ))
            totalSlides += pages.count
        }
    }

    // Print summary to stdout
    print("Compiled \(totalSlides) recap slides across \(lectures.count)/\(pdfFiles.count) slide decks (mode: \(opts.mode.rawValue))")
    for lec in lectures {
        let pageList = lec.pageIndices.map { "p\($0 + 1)" }.joined(separator: ", ")
        print("  \(lec.fileName): \(pageList)")
    }

    // Write Markdown
    if let mdPath = opts.outMarkdown {
        var md: [String] = []
        md.append("# \(opts.title)")
        md.append("")
        md.append("_Compiled \(totalSlides) recap slides from \(lectures.count) lectures (mode: `\(opts.mode.rawValue)`)._")
        md.append("")
        md.append("## Contents")
        md.append("")
        for lec in lectures {
            let pagesStr = lec.pageIndices.map { "\($0 + 1)" }.joined(separator: ", ")
            md.append("- [\(lec.title)](#\(slugify(lec.title))) (slides \(pagesStr))")
        }
        md.append("")
        md.append("---")
        md.append("")

        for lec in lectures {
            md.append("## \(lec.title)")
            md.append("")
            for idx in lec.pageIndices {
                let raw = lec.doc.page(at: idx)?.string ?? ""
                md.append(formatSlideMarkdown(pageNumber: idx + 1, rawText: raw))
            }
            md.append("---")
            md.append("")
        }

        let outURL = URL(fileURLWithPath: mdPath)
        try fm.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try md.joined(separator: "\n").write(to: outURL, atomically: true, encoding: .utf8)
        print("Wrote Markdown: \(mdPath)")
    }

    // Write combined PDF with per-lecture bookmarks
    if let pdfPath = opts.outPDF {
        let combined = PDFDocument()
        let rootOutline = PDFOutline()
        var outPageIndex = 0

        for lec in lectures {
            let firstOutPageIndex = outPageIndex
            for idx in lec.pageIndices {
                if let page = lec.doc.page(at: idx)?.copy() as? PDFPage {
                    combined.insert(page, at: outPageIndex)
                    outPageIndex += 1
                }
            }
            if let targetPage = combined.page(at: firstOutPageIndex) {
                let item = PDFOutline()
                item.label = lec.title
                item.destination = PDFDestination(page: targetPage, at: CGPoint(x: 0, y: targetPage.bounds(for: .mediaBox).height))
                rootOutline.insertChild(item, at: rootOutline.numberOfChildren)
            }
        }

        combined.outlineRoot = rootOutline
        let outURL = URL(fileURLWithPath: pdfPath)
        try fm.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard combined.write(to: outURL) else {
            fputs("Failed to write PDF to \(pdfPath)\n", stderr)
            exit(1)
        }
        print("Wrote PDF: \(pdfPath) (\(combined.pageCount) pages)")
    }
}

try main()
