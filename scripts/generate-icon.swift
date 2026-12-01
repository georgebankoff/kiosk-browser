#!/usr/bin/env swift
import AppKit

// Run from the repository root. Draw at every icon resolution to keep edges sharp.
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent(".build/AppIcon.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func writeIcon(pixels: Int, to destination: URL) throws {
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
        throw CocoaError(.fileWriteUnknown)
    }
    bitmap.size = NSSize(width: pixels, height: pixels)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    let transform = AffineTransform(scale: Double(pixels) / 1024)
    (transform as NSAffineTransform).concat()

    // Flat, square, near-black background: no rounding, border, gradient, or shadow.
    NSColor(srgbRed: 12.0 / 255, green: 12.0 / 255, blue: 12.0 / 255, alpha: 1).setFill()
    NSBezierPath(rect: NSRect(x: 0, y: 0, width: 1024, height: 1024)).fill()

    // A tilted, softly asymmetric cat mark with one playful wink.
    NSGraphicsContext.saveGraphicsState()
    let tilt = NSAffineTransform()
    tilt.translateX(by: 512, yBy: 512)
    tilt.rotate(byDegrees: -6)
    tilt.translateX(by: -512, yBy: -512)
    tilt.concat()
    let background = NSColor(srgbRed: 12.0 / 255, green: 12.0 / 255, blue: 12.0 / 255, alpha: 1)
    let foreground = NSColor(srgbRed: 0.94, green: 0.95, blue: 0.97, alpha: 1)
    let blue = NSColor(srgbRed: 10.0 / 255, green: 132.0 / 255, blue: 1, alpha: 1)
    let head = NSBezierPath()
    head.move(to: .init(x: 512, y: 292))
    head.curve(to: .init(x: 252, y: 456), controlPoint1: .init(x: 364, y: 292), controlPoint2: .init(x: 252, y: 344))
    head.curve(to: .init(x: 276, y: 626), controlPoint1: .init(x: 234, y: 516), controlPoint2: .init(x: 252, y: 588))
    head.line(to: .init(x: 270, y: 738))
    head.curve(to: .init(x: 300, y: 754), controlPoint1: .init(x: 267, y: 766), controlPoint2: .init(x: 283, y: 769))
    head.line(to: .init(x: 402, y: 680))
    head.curve(to: .init(x: 622, y: 680), controlPoint1: .init(x: 472, y: 700), controlPoint2: .init(x: 552, y: 700))
    head.line(to: .init(x: 724, y: 728))
    head.curve(to: .init(x: 754, y: 708), controlPoint1: .init(x: 743, y: 742), controlPoint2: .init(x: 758, y: 735))
    head.line(to: .init(x: 748, y: 626))
    head.curve(to: .init(x: 772, y: 456), controlPoint1: .init(x: 772, y: 588), controlPoint2: .init(x: 790, y: 516))
    head.curve(to: .init(x: 512, y: 292), controlPoint1: .init(x: 772, y: 344), controlPoint2: .init(x: 660, y: 292))
    head.close()
    foreground.setFill()
    head.fill()

    background.setFill()
    NSBezierPath(ovalIn: NSRect(x: 388, y: 494, width: 52, height: 56)).fill()
    background.setStroke()
    let wink = NSBezierPath()
    wink.lineWidth = 14
    wink.lineCapStyle = .round
    wink.move(to: .init(x: 586, y: 508))
    wink.curve(to: .init(x: 638, y: 508), controlPoint1: .init(x: 598, y: 532), controlPoint2: .init(x: 625, y: 536))
    wink.stroke()

    blue.setFill()
    let nose = NSBezierPath()
    nose.move(to: .init(x: 493, y: 452))
    nose.curve(to: .init(x: 531, y: 452), controlPoint1: .init(x: 502, y: 456), controlPoint2: .init(x: 522, y: 456))
    nose.curve(to: .init(x: 512, y: 428), controlPoint1: .init(x: 538, y: 447), controlPoint2: .init(x: 521, y: 430))
    nose.curve(to: .init(x: 493, y: 452), controlPoint1: .init(x: 503, y: 430), controlPoint2: .init(x: 486, y: 447))
    nose.close()
    nose.fill()

    background.setStroke()
    let smile = NSBezierPath()
    smile.lineWidth = 9
    smile.lineCapStyle = .round
    smile.lineJoinStyle = .round
    smile.move(to: .init(x: 486, y: 412))
    smile.curve(to: .init(x: 512, y: 420), controlPoint1: .init(x: 494, y: 400), controlPoint2: .init(x: 508, y: 402))
    smile.line(to: .init(x: 512, y: 430))
    smile.move(to: .init(x: 512, y: 420))
    smile.curve(to: .init(x: 546, y: 418), controlPoint1: .init(x: 516, y: 399), controlPoint2: .init(x: 537, y: 401))
    smile.stroke()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.restoreGraphicsState()
    guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try png.write(to: destination)
}

for size in [16, 32, 128, 256, 512] {
    try writeIcon(pixels: size, to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
    try writeIcon(pixels: size * 2, to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
try writeIcon(pixels: 1024, to: root.appendingPathComponent("Resources/AppIcon.png"))

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
print("Generated Resources/AppIcon.png and Resources/AppIcon.icns")
