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

    let tile = NSBezierPath(roundedRect: NSRect(x: 96, y: 96, width: 832, height: 832), xRadius: 184, yRadius: 184)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.24)
    shadow.shadowBlurRadius = 24
    shadow.shadowOffset = NSSize(width: 0, height: -10)
    shadow.set()
    NSColor(calibratedWhite: 0.12, alpha: 1).setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: NSColor(calibratedWhite: 0.105, alpha: 1),
               ending: NSColor(calibratedWhite: 0.175, alpha: 1))?.draw(in: tile, angle: 90)
    NSColor.white.withAlphaComponent(0.08).setStroke()
    tile.lineWidth = 2
    tile.stroke()

    // Four blue corners convey fullscreen; the small browser frame identifies the app.
    let blue = NSColor(srgbRed: 10.0 / 255, green: 132.0 / 255, blue: 1, alpha: 1)
    blue.setStroke()
    for points: [NSPoint] in [
        [.init(x: 236, y: 660), .init(x: 236, y: 768), .init(x: 344, y: 768)],
        [.init(x: 680, y: 768), .init(x: 788, y: 768), .init(x: 788, y: 660)],
        [.init(x: 788, y: 364), .init(x: 788, y: 256), .init(x: 680, y: 256)],
        [.init(x: 344, y: 256), .init(x: 236, y: 256), .init(x: 236, y: 364)]
    ] {
        let corner = NSBezierPath()
        corner.lineWidth = 34
        corner.lineCapStyle = .round
        corner.lineJoinStyle = .round
        corner.move(to: points[0])
        corner.line(to: points[1])
        corner.line(to: points[2])
        corner.stroke()
    }

    NSColor(srgbRed: 0.94, green: 0.94, blue: 0.96, alpha: 1).setStroke()
    let browser = NSBezierPath(roundedRect: NSRect(x: 300, y: 328, width: 424, height: 368), xRadius: 34, yRadius: 34)
    browser.lineWidth = 24
    browser.stroke()
    let divider = NSBezierPath()
    divider.lineWidth = 20
    divider.move(to: .init(x: 312, y: 620))
    divider.line(to: .init(x: 712, y: 620))
    divider.stroke()
    NSColor(srgbRed: 0.94, green: 0.94, blue: 0.96, alpha: 1).setFill()
    for x in [342, 374, 406] {
        NSBezierPath(ovalIn: NSRect(x: x, y: 650, width: 12, height: 12)).fill()
    }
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
