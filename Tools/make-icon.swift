// Draws the EdgeDial app icon and writes Resources/AppIcon.icns.
//
//   swift Tools/make-icon.swift
//
// The picture: a violet tile with a white dial coming in from its left edge.
// Part of the ring is lit and ends in a dot: a finger sliding along the edge.
//
// Everything is drawn on a 1024 x 1024 grid and scaled down for small sizes.

import AppKit

let grid = 1024.0

func color(_ hex: UInt32, _ alpha: Double = 1) -> CGColor {
    CGColor(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255, alpha: alpha)
}

func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
}

func drawIcon(in ctx: CGContext) {
    // Tile: the standard macOS icon shape, with a soft shadow under it.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.35))
    ctx.addPath(tilePath)
    ctx.setFillColor(color(0x5A3BE8))
    ctx.fillPath()
    ctx.restoreGState()

    // Everything else stays inside the tile, so the dial is cut off by its left edge.
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    ctx.drawLinearGradient(gradient([color(0x8466FF), color(0x4424CC)]),
                           start: CGPoint(x: 512, y: tile.maxY), end: CGPoint(x: 512, y: tile.minY), options: [])

    // The dial: a ring whose centre sits near the left edge of the tile.
    let centre = CGPoint(x: tile.minX + 236, y: 512)
    let radius = 318.0
    let lineWidth = 92.0
    func point(_ degrees: Double) -> CGPoint {
        CGPoint(x: centre.x + radius * cos(degrees * .pi / 180), y: centre.y + radius * sin(degrees * .pi / 180))
    }

    // Dim track, the whole ring.
    ctx.addArc(center: centre, radius: radius, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
    ctx.setStrokeColor(color(0xFFFFFF, 0.22))
    ctx.setLineWidth(lineWidth)
    ctx.strokePath()

    // Lit part, from the lower right up to where the finger is.
    let from = -138.0, to = 48.0
    ctx.addArc(center: centre, radius: radius, startAngle: from * .pi / 180, endAngle: to * .pi / 180, clockwise: false)
    ctx.setStrokeColor(color(0xFFFFFF))
    ctx.setLineWidth(lineWidth)
    ctx.setLineCap(.round)
    ctx.strokePath()

    // The finger: a white dot, a little larger than the ring, with a soft shadow.
    let knob = point(to)
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: color(0x1B0A66, 0.55))
    ctx.setFillColor(color(0xFFFFFF))
    ctx.fillEllipse(in: CGRect(x: knob.x - 78, y: knob.y - 78, width: 156, height: 156))
    ctx.restoreGState()
}

func png(pixels: Int) -> Data {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: Double(pixels) / grid, y: Double(pixels) / grid)
    drawIcon(in: ctx)
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let iconset = fm.temporaryDirectory.appendingPathComponent("EdgeDial-\(ProcessInfo.processInfo.processIdentifier).iconset")
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try png(pixels: points).write(to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try png(pixels: points * 2).write(to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}

try fm.createDirectory(atPath: "Resources", withIntermediateDirectories: true)
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
try? fm.removeItem(at: iconset)
print(iconutil.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")

// Optional: `swift Tools/make-icon.swift preview.png` also saves the 1024 px picture.
if CommandLine.arguments.count > 1 {
    try png(pixels: 1024).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
}
