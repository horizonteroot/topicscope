// Draws the application icon and writes an .iconset folder.
// Usage: swift scripts/make-icon.swift <output.iconset>
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func render(_ pixels: Int) -> Data {
    let size = CGFloat(pixels)
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let context = NSGraphicsContext.current!.cgContext

    // Rounded background with a vertical gradient.
    let inset = size * 0.09
    let rect = CGRect(x: inset, y: inset, width: size - 2 * inset, height: size - 2 * inset)
    let background = CGPath(roundedRect: rect, cornerWidth: size * 0.19, cornerHeight: size * 0.19, transform: nil)
    context.addPath(background)
    context.clip()
    let colors = [
        CGColor(red: 0.17, green: 0.63, blue: 0.72, alpha: 1),
        CGColor(red: 0.09, green: 0.27, blue: 0.38, alpha: 1),
    ] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size), end: CGPoint(x: 0, y: 0), options: [])

    // A small topic tree: one root, three leaves.
    let root = CGPoint(x: size * 0.30, y: size * 0.70)
    let leaves = [0.70, 0.50, 0.30].map { CGPoint(x: size * 0.68, y: size * $0) }
    context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.9))
    context.setLineWidth(size * 0.035)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    let trunkX = size * 0.30
    context.move(to: root)
    context.addLine(to: CGPoint(x: trunkX, y: leaves[2].y))
    for leaf in leaves {
        context.move(to: CGPoint(x: trunkX, y: leaf.y))
        context.addLine(to: leaf)
    }
    context.strokePath()

    func dot(_ center: CGPoint, _ radius: CGFloat, _ color: CGColor) {
        context.setFillColor(color)
        context.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
    }
    dot(root, size * 0.075, CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    dot(leaves[0], size * 0.055, CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    dot(leaves[1], size * 0.055, CGColor(red: 0.98, green: 0.75, blue: 0.18, alpha: 1))
    dot(leaves[2], size * 0.055, CGColor(red: 1, green: 1, blue: 1, alpha: 1))

    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
    try render(points * scale).write(to: output.appendingPathComponent(name))
}
