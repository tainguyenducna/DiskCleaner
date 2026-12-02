// Draws the DiskCleaner app icon and writes every size macOS needs into an .appiconset.
//
//   swift scripts/make-icon.swift DiskCleaner/Resources/Assets.xcassets/AppIcon.appiconset
//
// Layout follows the macOS icon grid: a rounded square of 824 pt inside a 1024 pt canvas,
// with a soft shadow below it.
import AppKit

let outputDir = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "AppIcon.appiconset")

func drawIcon(size: CGFloat) -> NSBitmapImageRep {
    let pixels = Int(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = size / 1024
    NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)

    // Background shape with shadow.
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    let shape = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.30)
    shadow.shadowBlurRadius = 28
    shadow.shadowOffset = NSSize(width: 0, height: -12)
    shadow.set()
    NSColor.black.setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    let gradient = NSGradient(colors: [
        NSColor(srgbRed: 0.16, green: 0.42, blue: 0.98, alpha: 1),
        NSColor(srgbRed: 0.05, green: 0.74, blue: 0.80, alpha: 1),
    ])!
    gradient.draw(in: shape, angle: -60)

    // Soft highlight on the upper half.
    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    let highlight = NSGradient(colors: [NSColor.white.withAlphaComponent(0.22), NSColor.white.withAlphaComponent(0)])!
    highlight.draw(in: NSRect(x: 100, y: 512, width: 824, height: 412), angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // Drive.
    func symbol(_ name: String, pointSize: CGFloat, color: NSColor) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
            .applying(.init(paletteColors: [color]))
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(config)!
    }
    let drive = symbol("internaldrive.fill", pointSize: 360, color: .white)
    let driveSize = drive.size
    let driveRect = NSRect(
        x: 490 - driveSize.width / 2, y: 410 - driveSize.height / 2,
        width: driveSize.width, height: driveSize.height
    )
    NSGraphicsContext.saveGraphicsState()
    let driveShadow = NSShadow()
    driveShadow.shadowColor = NSColor.black.withAlphaComponent(0.18)
    driveShadow.shadowBlurRadius = 16
    driveShadow.shadowOffset = NSSize(width: 0, height: -8)
    driveShadow.set()
    drive.draw(in: driveRect)
    NSGraphicsContext.restoreGraphicsState()

    // Sparkles ("clean"), drawn as vector four-point stars so they stay sharp at 16 px.
    func star(center: NSPoint, radius: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()
        let pinch = radius * 0.18
        let tips = [NSPoint(x: 0, y: radius), NSPoint(x: radius, y: 0), NSPoint(x: 0, y: -radius), NSPoint(x: -radius, y: 0)]
        let waists = [NSPoint(x: pinch, y: pinch), NSPoint(x: pinch, y: -pinch), NSPoint(x: -pinch, y: -pinch), NSPoint(x: -pinch, y: pinch)]
        path.move(to: NSPoint(x: center.x + tips[0].x, y: center.y + tips[0].y))
        for index in 0..<4 {
            let next = tips[(index + 1) % 4]
            path.curve(
                to: NSPoint(x: center.x + next.x, y: center.y + next.y),
                controlPoint1: NSPoint(x: center.x + waists[index].x, y: center.y + waists[index].y),
                controlPoint2: NSPoint(x: center.x + waists[index].x, y: center.y + waists[index].y)
            )
        }
        path.close()
        return path
    }
    NSGraphicsContext.saveGraphicsState()
    let glow = NSShadow()
    glow.shadowColor = NSColor(srgbRed: 1, green: 0.85, blue: 0.3, alpha: 0.55)
    glow.shadowBlurRadius = 18
    glow.set()
    NSColor(srgbRed: 1, green: 0.90, blue: 0.40, alpha: 1).setFill()
    star(center: NSPoint(x: 712, y: 718), radius: 118).fill()
    NSColor.white.setFill()
    star(center: NSPoint(x: 580, y: 790), radius: 52).fill()
    star(center: NSPoint(x: 806, y: 572), radius: 40).fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

// (file name, pixel size) for each slot of a macOS app icon set.
let slots: [(size: Int, scale: Int)] = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

var images: [[String: String]] = []
for slot in slots {
    let pixels = slot.size * slot.scale
    let name = "icon_\(slot.size)x\(slot.size)\(slot.scale == 2 ? "@2x" : "").png"
    let png = drawIcon(size: CGFloat(pixels)).representation(using: .png, properties: [:])!
    try png.write(to: outputDir.appendingPathComponent(name))
    images.append(["idiom": "mac", "size": "\(slot.size)x\(slot.size)", "scale": "\(slot.scale)x", "filename": name])
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try json.write(to: outputDir.appendingPathComponent("Contents.json"))
print("Wrote \(slots.count) icons to \(outputDir.path)")
