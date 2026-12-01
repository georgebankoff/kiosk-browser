#!/usr/bin/env swift
import AppKit

// Run from the repository root. Package the 3D artwork with a macOS icon silhouette.
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)

func writeIcon(artwork: NSImage, pixels: Int, to destination: URL) throws {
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

    // Classic ICNS icons need their own rounded silhouette and transparent margins.
    context.cgContext.clear(CGRect(x: 0, y: 0, width: 1024, height: 1024))
    let body = NSRect(x: 100, y: 100, width: 824, height: 824)
    NSBezierPath(roundedRect: body, xRadius: 184, yRadius: 184).addClip()
    artwork.draw(in: body, from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try png.write(to: destination)
}

for name in ["AppIcon", "AppIconPink"] {
    let sourceURL = root.appendingPathComponent("Resources/\(name)-3D.png")
    guard let artwork = NSImage(contentsOf: sourceURL), artwork.isValid else {
        throw CocoaError(.fileReadCorruptFile)
    }
    let iconset = root.appendingPathComponent(".build/\(name).iconset", isDirectory: true)
    try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
    for size in [16, 32, 128, 256, 512] {
        try writeIcon(artwork: artwork, pixels: size, to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
        try writeIcon(artwork: artwork, pixels: size * 2, to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
    }
    try writeIcon(artwork: artwork, pixels: 1024, to: root.appendingPathComponent("Resources/\(name).png"))
    let iconutil = Process()
    iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    iconutil.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/\(name).icns").path]
    try iconutil.run()
    iconutil.waitUntilExit()
    guard iconutil.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    print("Generated Resources/\(name).png and Resources/\(name).icns")
}
