// Writes the synthetic slide PDFs used by LecternSlidesTests.
// Usage: swift tools/make-slide-fixtures.swift Tests/Fixtures/slides
// Everything drawn here is made up. Re-running overwrites the files.

import CoreGraphics
import CoreText
import Foundation

/// A PDF to write. Each page is a list of lines; the first line is the title.
struct Deck {
    let name: String
    let pages: [[String]]
    var password: String? = nil
}

let decks = [
    Deck(name: "deck-three-slides.pdf", pages: [
        ["Relational Algebra", "Selection and projection", "Relations are sets of tuples"],
        ["Joins", "Natural join matches shared column names", "Theta join uses any predicate"],
        ["Aggregates", "   GROUP BY   ", "", "COUNT and SUM"],
    ]),
    Deck(name: "deck-blank-slides.pdf", pages: [
        [],
        ["SQL Basics", "SELECT and FROM"],
        [],
    ]),
    Deck(name: "deck-locked.pdf", pages: [["Locked deck"]], password: "fixture-only"),
]

/// Draws the lines top to bottom in Helvetica; an empty line only adds space.
func draw(_ lines: [String], in context: CGContext, pageHeight: CGFloat) {
    var y = pageHeight - 96
    for (index, text) in lines.enumerated() {
        let isTitle = index == 0
        if !text.isEmpty {
            let font = CTFontCreateWithName("Helvetica" as CFString, isTitle ? 40 : 26, nil)
            let attributes = [kCTFontAttributeName: font] as CFDictionary
            let string = CFAttributedStringCreate(nil, text as CFString, attributes)!
            context.textPosition = CGPoint(x: 72, y: y)
            CTLineDraw(CTLineCreateWithAttributedString(string), context)
        }
        y -= isTitle ? 64 : 40
    }
}

/// Writes one deck as a 960x540 PDF, encrypted if it has a password.
func writeDeck(_ deck: Deck, to directory: URL) throws {
    var mediaBox = CGRect(x: 0, y: 0, width: 960, height: 540)
    let data = NSMutableData()
    var auxiliary: [CFString: Any] = [kCGPDFContextTitle: "Synthetic test deck"]
    if let password = deck.password {
        auxiliary[kCGPDFContextUserPassword] = password
        auxiliary[kCGPDFContextOwnerPassword] = password
    }
    guard let consumer = CGDataConsumer(data: data),
          let context = CGContext(consumer: consumer, mediaBox: &mediaBox, auxiliary as CFDictionary)
    else {
        throw CocoaError(.fileWriteUnknown)
    }
    for lines in deck.pages {
        var pageBox = mediaBox
        context.beginPage(mediaBox: &pageBox)
        draw(lines, in: context, pageHeight: mediaBox.height)
        context.endPage()
    }
    context.closePDF()
    try (data as Data).write(to: directory.appending(path: deck.name))
    print("wrote \(deck.name)")
}

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    print("usage: swift tools/make-slide-fixtures.swift <output-directory>")
    exit(64)
}

do {
    let directory = URL(fileURLWithPath: arguments[1], isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    for deck in decks {
        try writeDeck(deck, to: directory)
    }
} catch {
    print("error: \(error)")
    exit(1)
}
