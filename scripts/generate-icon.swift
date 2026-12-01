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

    // A rounded cat silhouette with large eyes stays readable in the Dock.
    let blue = NSColor(srgbRed: 10.0 / 255, green: 132.0 / 255, blue: 1, alpha: 1)
    let ink = NSColor(srgbRed: 0.15, green: 0.16, blue: 0.18, alpha: 1)
    let head = NSBezierPath()
    head.move(to: .init(x: 512, y: 300))
    head.curve(to: .init(x: 258, y: 430), controlPoint1: .init(x: 366, y: 300), controlPoint2: .init(x: 258, y: 334))
    head.curve(to: .init(x: 278, y: 622), controlPoint1: .init(x: 238, y: 492), controlPoint2: .init(x: 246, y: 564))
    head.curve(to: .init(x: 264, y: 786), controlPoint1: .init(x: 266, y: 675), controlPoint2: .init(x: 253, y: 752))
    head.curve(to: .init(x: 295, y: 800), controlPoint1: .init(x: 268, y: 804), controlPoint2: .init(x: 283, y: 810))
    head.line(to: .init(x: 405, y: 718))
    head.curve(to: .init(x: 619, y: 718), controlPoint1: .init(x: 469, y: 742), controlPoint2: .init(x: 555, y: 742))
    head.line(to: .init(x: 729, y: 800))
    head.curve(to: .init(x: 760, y: 786), controlPoint1: .init(x: 741, y: 810), controlPoint2: .init(x: 756, y: 804))
    head.curve(to: .init(x: 746, y: 622), controlPoint1: .init(x: 771, y: 752), controlPoint2: .init(x: 758, y: 675))
    head.curve(to: .init(x: 766, y: 430), controlPoint1: .init(x: 778, y: 564), controlPoint2: .init(x: 786, y: 492))
    head.curve(to: .init(x: 512, y: 300), controlPoint1: .init(x: 766, y: 334), controlPoint2: .init(x: 658, y: 300))
    head.close()
    NSGradient(starting: NSColor(srgbRed: 0.90, green: 0.92, blue: 0.95, alpha: 1),
               ending: NSColor(srgbRed: 0.99, green: 0.99, blue: 1, alpha: 1))?.draw(in: head, angle: 90)

    blue.setFill()
    for mirrored in [false, true] {
        NSGraphicsContext.saveGraphicsState()
        if mirrored {
            let mirror = NSAffineTransform()
            mirror.translateX(by: 1024, yBy: 0)
            mirror.scaleX(by: -1, yBy: 1)
            mirror.concat()
        }
        let ear = NSBezierPath()
        ear.move(to: .init(x: 298, y: 751))
        ear.curve(to: .init(x: 310, y: 658), controlPoint1: .init(x: 294, y: 724), controlPoint2: .init(x: 301, y: 681))
        ear.curve(to: .init(x: 373, y: 698), controlPoint1: .init(x: 328, y: 677), controlPoint2: .init(x: 351, y: 691))
        ear.curve(to: .init(x: 298, y: 751), controlPoint1: .init(x: 349, y: 717), controlPoint2: .init(x: 321, y: 738))
        ear.close()
        ear.fill()

        blue.withAlphaComponent(0.18).setFill()
        NSBezierPath(ovalIn: NSRect(x: 327, y: 453, width: 72, height: 30)).fill()
        ink.setFill()
        NSBezierPath(ovalIn: NSRect(x: 388, y: 506, width: 44, height: 60)).fill()
        NSColor.white.setFill()
        NSBezierPath(ovalIn: NSRect(x: 398, y: 544, width: 11, height: 11)).fill()
        ink.withAlphaComponent(0.55).setStroke()
        for (from, to): (NSPoint, NSPoint) in [
            (.init(x: 291, y: 493), .init(x: 341, y: 482)),
            (.init(x: 291, y: 451), .init(x: 339, y: 457))
        ] {
            let whisker = NSBezierPath()
            whisker.lineWidth = 8
            whisker.lineCapStyle = .round
            whisker.move(to: from)
            whisker.line(to: to)
            whisker.stroke()
        }
        blue.setFill()
        NSGraphicsContext.restoreGraphicsState()
    }

    blue.setFill()
    let nose = NSBezierPath()
    nose.move(to: .init(x: 497, y: 481))
    nose.curve(to: .init(x: 527, y: 481), controlPoint1: .init(x: 505, y: 485), controlPoint2: .init(x: 519, y: 485))
    nose.curve(to: .init(x: 512, y: 462), controlPoint1: .init(x: 534, y: 476), controlPoint2: .init(x: 520, y: 464))
    nose.curve(to: .init(x: 497, y: 481), controlPoint1: .init(x: 504, y: 464), controlPoint2: .init(x: 490, y: 476))
    nose.close()
    nose.fill()
    ink.setStroke()
    let smile = NSBezierPath()
    smile.lineWidth = 9
    smile.lineCapStyle = .round
    smile.lineJoinStyle = .round
    smile.move(to: .init(x: 486, y: 442))
    smile.curve(to: .init(x: 512, y: 452), controlPoint1: .init(x: 494, y: 430), controlPoint2: .init(x: 510, y: 432))
    smile.line(to: .init(x: 512, y: 462))
    smile.move(to: .init(x: 512, y: 452))
    smile.curve(to: .init(x: 538, y: 442), controlPoint1: .init(x: 514, y: 432), controlPoint2: .init(x: 530, y: 430))
    smile.stroke()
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
