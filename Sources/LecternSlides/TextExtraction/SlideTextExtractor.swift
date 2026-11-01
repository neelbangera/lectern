import PDFKit

/// Why a slide PDF can't be read.
public enum SlideTextError: Error, Equatable, Sendable {
    /// The file is missing or PDFKit can't open it as a PDF.
    case unreadable(URL)
    /// The PDF has a password, so its pages can't be read.
    case locked(URL)
}

/// Reads slide PDFs into Markdown with PDFKit.
public enum SlideTextExtractor {
    /// Reads every page of the PDF at `url` into `## Slide N` sections.
    public static func extract(from url: URL) throws -> SlideText {
        guard let document = PDFDocument(url: url) else {
            throw SlideTextError.unreadable(url)
        }
        guard !document.isLocked else {
            throw SlideTextError.locked(url)
        }
        let pageTexts = (0..<document.pageCount).map { document.page(at: $0)?.string ?? "" }
        return SlideText(pageTexts: pageTexts)
    }
}
