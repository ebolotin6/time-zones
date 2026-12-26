// Draws the app icon. Run `swift icon.swift` to rewrite App/AppIcon.icns.
import AppKit

func draw(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let unit = CGFloat(pixels) / 1024 // drawn on Apple's 1024 grid: an 824 tile with rounded corners
    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
        NSRect(x: x * unit, y: y * unit, width: w * unit, height: h * unit)
    }
    let tile = NSBezierPath(roundedRect: rect(100, 100, 824, 824), xRadius: 185 * unit, yRadius: 185 * unit)
    NSGradient(starting: NSColor(white: 0.24, alpha: 1), ending: NSColor(white: 0.1, alpha: 1))!.draw(in: tile, angle: -90)

    // Two exact times, three hours apart: the second city dimmer than the first.
    let base = NSFont.systemFont(ofSize: 270 * unit, weight: .bold)
    let font = NSFont(descriptor: base.fontDescriptor.withDesign(.rounded)!, size: 270 * unit)!
    for (text, alpha, baseline) in [("6:30", 1.0, 552.0), ("9:30", 0.45, 278.0)] {
        let line = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor(white: 1, alpha: alpha)])
        line.draw(at: NSPoint(x: (CGFloat(pixels) - line.size().width) / 2, y: baseline * unit + font.descender))
    }
    NSGraphicsContext.current = nil
    return rep.representation(using: .png, properties: [:])!
}

let folder = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try! draw(size).write(to: folder.appendingPathComponent("icon_\(size)x\(size).png"))
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", folder.path, "-o", "App/AppIcon.icns"]
try! tool.run()
tool.waitUntilExit()
try! FileManager.default.removeItem(at: folder)
