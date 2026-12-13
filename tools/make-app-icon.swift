// Draws Lectern's app icon: a white lectern holding a play button on a blue tile.
// Usage: swift tools/make-app-icon.swift Resources/AppIcon.icns
// Writes the PNG sizes macOS wants into a temporary .iconset, then runs iconutil.
// Re-running overwrites the file.

import AppKit
import CoreGraphics
import Foundation

/// Draws the icon on a 1024-point canvas, scaled to `size` pixels. CoreGraphics
/// puts the origin at the bottom left, so larger y is higher up.
func drawIcon(size: Int) -> Data {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)

    func rgb(_ hex: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
                blue: CGFloat(hex & 0xff) / 255, alpha: 1)
    }

    // The tile: the standard macOS grid's 824-point rounded square, with its drop shadow.
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                      cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28,
                  color: CGColor(gray: 0, alpha: 0.35))
    ctx.addPath(tile)
    ctx.setFillColor(rgb(0x2e5bd8))
    ctx.fillPath()
    ctx.restoreGState()

    // A gentle top-to-bottom shade, as stock macOS icons have.
    ctx.saveGState()
    ctx.addPath(tile)
    ctx.clip()
    let shade = CGGradient(colorsSpace: space, colors: [rgb(0x4f7cf0), rgb(0x2448b8)] as CFArray,
                           locations: [0, 1])!
    ctx.drawLinearGradient(shade, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    ctx.restoreGState()

    // The lectern, front on: a slanted reading board, a column, and a base. Each part is
    // filled and stroked with round joins so its corners come out softly rounded.
    let white = CGColor(gray: 1, alpha: 1)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: CGColor(gray: 0, alpha: 0.25))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.setFillColor(white)
    ctx.setStrokeColor(white)
    ctx.setLineJoin(.round)
    ctx.setLineWidth(36)

    func shape(_ points: [CGPoint]) {
        ctx.addLines(between: points)
        ctx.closePath()
        ctx.drawPath(using: .fillStroke)
    }
    // Reading board, wider at the top as a tilted board looks from in front.
    shape([CGPoint(x: 330, y: 560), CGPoint(x: 694, y: 560), CGPoint(x: 744, y: 744), CGPoint(x: 280, y: 744)])
    // Column, narrowing slightly toward the board.
    shape([CGPoint(x: 452, y: 300), CGPoint(x: 572, y: 300), CGPoint(x: 552, y: 540), CGPoint(x: 472, y: 540)])
    // Base.
    shape([CGPoint(x: 362, y: 252), CGPoint(x: 662, y: 252), CGPoint(x: 662, y: 290), CGPoint(x: 362, y: 290)])
    ctx.endTransparencyLayer()
    ctx.restoreGState()

    // The play button on the board, in the tile's blue.
    ctx.setFillColor(rgb(0x2e5bd8))
    ctx.setStrokeColor(rgb(0x2e5bd8))
    ctx.setLineJoin(.round)
    ctx.setLineWidth(22)
    ctx.addLines(between: [CGPoint(x: 488, y: 594), CGPoint(x: 488, y: 710), CGPoint(x: 582, y: 652)])
    ctx.closePath()
    ctx.drawPath(using: .fillStroke)

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

let output = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.icns")
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try drawIcon(size: points).write(to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try drawIcon(size: points * 2).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }
print("Wrote \(output.path)")
