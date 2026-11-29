#!/usr/bin/env swift
// Renders the SaeIt app icon. Run from the repository root with:
//   swift scripts/make_icon.swift

import AppKit

func drawIcon(px: Int, mark: NSImage) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let s = CGFloat(px)
    // Apple's icon grid: ~9.8% margin, ~18.1% corner radius.
    let margin = s * 0.098
    let squareRect = NSRect(x: margin, y: margin, width: s - margin * 2, height: s - margin * 2)
    let square = NSBezierPath(roundedRect: squareRect, xRadius: s * 0.181, yRadius: s * 0.181)

    let slate = NSColor(srgbRed: 0.153, green: 0.170, blue: 0.248, alpha: 1)
    let graphite = NSColor(srgbRed: 0.049, green: 0.056, blue: 0.086, alpha: 1)
    NSGradient(starting: slate, ending: graphite)!.draw(in: square, angle: -80)

    NSColor(srgbRed: 0.70, green: 0.75, blue: 1.0, alpha: 0.22).setStroke()
    square.lineWidth = max(1, s * 0.004)
    square.stroke()

    let scale = min(squareRect.width / mark.size.width, squareRect.height / mark.size.height)
    let markSize = NSSize(width: mark.size.width * scale, height: mark.size.height * scale)
    let markFrame = NSRect(
        x: squareRect.midX - markSize.width / 2,
        y: squareRect.midY - markSize.height / 2,
        width: markSize.width,
        height: markSize.height
    )
    NSGraphicsContext.current?.imageInterpolation = .high
    mark.draw(in: markFrame)

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let temporaryDirectory = FileManager.default.temporaryDirectory
    .appendingPathComponent("saeit-icon-\(UUID().uuidString)", isDirectory: true)
let iconsetURL = temporaryDirectory.appendingPathComponent("AppIcon.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

let markURL = URL(fileURLWithPath: "site/mark.png")
guard let mark = NSImage(contentsOf: markURL), mark.size.width > 0, mark.size.height > 0 else {
    throw CocoaError(.fileReadCorruptFile, userInfo: [NSURLErrorKey: markURL])
}

let entries: [(size: Int, scale: Int)] = [
    (16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2),
    (256, 1), (256, 2), (512, 1), (512, 2),
]
for entry in entries {
    let px = entry.size * entry.scale
    let rep = drawIcon(px: px, mark: mark)
    let suffix = entry.scale == 2 ? "@2x" : ""
    let name = "icon_\(entry.size)x\(entry.size)\(suffix).png"
    let png = rep.representation(using: .png, properties: [:])!
    try png.write(to: iconsetURL.appendingPathComponent(name))
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetURL.path, "-o", "Sources/SaeIt/Resources/AppIcon.icns"]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else {
    throw NSError(domain: "SaeIt icon generator", code: Int(process.terminationStatus))
}
print("wrote Sources/SaeIt/Resources/AppIcon.icns")
