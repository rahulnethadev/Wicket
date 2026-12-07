// Draws Wicket's app icon and writes every size the asset catalog needs.
// Usage: swift scripts/make-icon.swift Wicket/Assets.xcassets/AppIcon.appiconset
import AppKit

let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func drawIcon(size: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = size / 1024

    // macOS icon grid: 824pt rounded square centred in 1024.
    let inset = 100 * s
    let tile = NSRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185 * s, yRadius: 185 * s)

    // Soft drop shadow
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = 24 * s
    shadow.shadowOffset = NSSize(width: 0, height: -10 * s)
    shadow.set()
    NSColor.black.setFill()
    tilePath.fill()
    NSGraphicsContext.restoreGraphicsState()

    // Pitch-green gradient
    NSGraphicsContext.saveGraphicsState()
    tilePath.addClip()
    NSGradient(colors: [NSColor(red: 0.16, green: 0.55, blue: 0.33, alpha: 1),
                        NSColor(red: 0.05, green: 0.30, blue: 0.20, alpha: 1)])!
        .draw(in: tile, angle: -90)

    // Crease line
    NSColor.white.withAlphaComponent(0.85).setFill()
    NSBezierPath(rect: NSRect(x: tile.minX, y: 330 * s, width: tile.width, height: 14 * s)).fill()

    // Three stumps
    let stumpW = 58 * s, gap = 44 * s, stumpH = 440 * s, baseY = 300 * s
    let totalW = 3 * stumpW + 2 * gap
    let startX = (size - totalW) / 2
    for i in 0..<3 {
        let x = startX + CGFloat(i) * (stumpW + gap)
        let stump = NSBezierPath(roundedRect: NSRect(x: x, y: baseY, width: stumpW, height: stumpH),
                                 xRadius: stumpW / 2, yRadius: stumpW / 2)
        NSGradient(colors: [NSColor(red: 1.0, green: 0.97, blue: 0.90, alpha: 1),
                            NSColor(red: 0.93, green: 0.86, blue: 0.72, alpha: 1)])!
            .draw(in: stump, angle: 0)
    }

    // Bails
    NSColor(red: 1.0, green: 0.97, blue: 0.90, alpha: 1).setFill()
    let bailY = baseY + stumpH + 14 * s
    for i in 0..<2 {
        let x = startX + CGFloat(i) * (stumpW + gap) + stumpW / 2 + 4 * s
        NSBezierPath(roundedRect: NSRect(x: x, y: bailY, width: stumpW + gap - 8 * s, height: 26 * s),
                     xRadius: 13 * s, yRadius: 13 * s).fill()
    }

    // Red ball, bottom right
    let ballR = 92 * s
    let ballC = NSPoint(x: 700 * s, y: 250 * s)
    let ball = NSBezierPath(ovalIn: NSRect(x: ballC.x - ballR, y: ballC.y - ballR, width: 2 * ballR, height: 2 * ballR))
    NSGraphicsContext.saveGraphicsState()
    let ballShadow = NSShadow()
    ballShadow.shadowColor = NSColor.black.withAlphaComponent(0.4)
    ballShadow.shadowBlurRadius = 18 * s
    ballShadow.shadowOffset = NSSize(width: 0, height: -8 * s)
    ballShadow.set()
    NSGradient(colors: [NSColor(red: 0.93, green: 0.22, blue: 0.20, alpha: 1),
                        NSColor(red: 0.62, green: 0.07, blue: 0.08, alpha: 1)])!
        .draw(in: ball, relativeCenterPosition: NSPoint(x: -0.35, y: 0.35))
    NSGraphicsContext.restoreGraphicsState()

    // Seam
    NSGraphicsContext.saveGraphicsState()
    ball.addClip()
    let seam = NSBezierPath()
    seam.move(to: NSPoint(x: ballC.x - ballR, y: ballC.y - ballR * 0.55))
    seam.curve(to: NSPoint(x: ballC.x + ballR, y: ballC.y + ballR * 0.55),
               controlPoint1: NSPoint(x: ballC.x - ballR * 0.2, y: ballC.y - ballR * 0.3),
               controlPoint2: NSPoint(x: ballC.x + ballR * 0.2, y: ballC.y + ballR * 0.3))
    seam.lineWidth = 9 * s
    NSColor(red: 1, green: 0.92, blue: 0.85, alpha: 0.9).setStroke()
    let dash: [CGFloat] = [14 * s, 9 * s]
    seam.setLineDash(dash, count: 2, phase: 0)
    seam.stroke()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState() // tile clip
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = points * scale
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let data = drawIcon(size: CGFloat(px)).representation(using: .png, properties: [:])!
        try data.write(to: outDir.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try json.write(to: outDir.appendingPathComponent("Contents.json"))
print("Wrote \(images.count) icon sizes to \(outDir.path)")
