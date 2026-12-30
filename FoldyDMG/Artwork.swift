import AppKit
import Foundation

// Finder's content area is 700 × 424 pt. The two icons are live Finder items.
// Render a separate staging preview with the icons for layout checks.
let output = URL(fileURLWithPath: CommandLine.arguments[1])
let appIcon = NSImage(contentsOfFile: "dist/Foldy.app/Contents/Resources/Foldy.icns")!
let applications = NSImage(contentsOfFile: "/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/ApplicationsFolderIcon.icns") ?? NSWorkspace.shared.icon(forFile: "/Applications")
let navy = 0x112644
let blue = 0x165cea
typealias Point = CGPoint

func color(_ rgb: Int, _ alpha: Double = 1) -> NSColor {
    NSColor(srgbRed: Double(rgb >> 16) / 255,
            green: Double(rgb >> 8 & 255) / 255,
            blue: Double(rgb & 255) / 255, alpha: alpha)
}

func render(_ filename: String, scale: Int, preview: Bool = false) throws {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 700 * scale, pixelsHigh: 424 * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    defer { NSGraphicsContext.current = nil }
    let g = context.cgContext
    g.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    func point(_ x: Double, _ y: Double) -> Point { Point(x: x, y: 424 - y) }
    func gradient(_ top: Int, _ bottom: Int, _ a: Point, _ b: Point) {
        let colors = [color(top).cgColor, color(bottom).cgColor] as CFArray
        let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: colors, locations: nil)!
        g.drawLinearGradient(grad, start: a, end: b,
                             options: [.drawsAfterEndLocation, .drawsBeforeStartLocation])
    }
    func facet(_ triangle: [Point], _ top: Int, _ bottom: Int) {
        g.saveGState()
        g.addLines(between: triangle)
        g.closePath()
        let box = g.boundingBoxOfPath
        g.clip()
        gradient(top, bottom, .init(x: box.minX, y: box.maxY), .init(x: box.maxX, y: box.minY))
        g.restoreGState()
    }
    func label(_ text: String, _ x: Double, _ y: Double, _ size: CGFloat,
               _ ink: Int, _ weight: NSFont.Weight, italic: Bool = false) {
        let system = NSFont.systemFont(ofSize: size, weight: weight)
        let rounded = system.fontDescriptor.withDesign(.rounded) ?? system.fontDescriptor
        let font = italic ? NSFont(name: "Georgia-Italic", size: size)! :
            NSFont(descriptor: rounded, size: size)!
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: color(ink), .kern: size * (italic ? -0.015 : -0.026)]
        let box = text.size(withAttributes: attrs)
        text.draw(at: point(x - box.width / 2, y + box.height / 2), withAttributes: attrs)
    }

    gradient(0xfffefa, 0xf2f0e8, point(190, 0), point(400, 458))
    // A gently raised paper corner.
    g.saveGState()
    g.setShadow(offset: .init(width: -3, height: -3), blur: 9,
                color: color(0x2b3b52, 0.23).cgColor)
    g.beginTransparencyLayer(auxiliaryInfo: nil)
    facet([point(642, 424), point(700, 366), point(644, 369)], 0xf6f5ef, 0xffffff)
    g.endTransparencyLayer()
    g.restoreGState()
    facet([point(642, 424), point(700, 366), point(700, 424)], 0xe2e7ef, 0xeef2fa)

    // A folded paper airplane with a looping flight path.
    g.setLineCap(.round)
    g.setLineJoin(.round)
    g.saveGState()
    g.setStrokeColor(color(blue, 0.56).cgColor)
    g.setLineWidth(1.65)
    g.setLineDash(phase: 2, lengths: [5, 6])
    g.move(to: point(481, -8))
    g.addCurve(to: point(531, 54), control1: point(474, 29), control2: point(542, 22))
    g.addCurve(to: point(506, 53), control1: point(522, 80), control2: point(488, 71))
    g.addCurve(to: point(582, 82), control1: point(530, 29), control2: point(538, 108))
    g.strokePath()
    g.restoreGState()
    g.saveGState()
    g.setShadow(offset: .init(width: 3, height: -6), blur: 7,
                color: color(0x174994, 0.26).cgColor)
    g.beginTransparencyLayer(auxiliaryInfo: nil)
    let tip = point(663, 24)
    facet([point(553, 51), point(581, 69), tip], 0x8dcfff, 0x237bfb)
    facet([point(581, 69), point(582, 91), tip], 0x125dea, 0x0c3d91)
    facet([point(582, 91), point(595, 75), tip], 0x06296e, 0x0f61dd)
    facet([point(590, 72), point(613, 100), tip], 0x58b6ff, 0x0757de)
    g.endTransparencyLayer()
    g.restoreGState()

    label("Foldy", 350, 62, 52, navy, .bold)
    label("Origami for MacBook", 350, 109, 23, blue, .medium, italic: true)

    g.setStrokeColor(color(blue).cgColor)
    g.setLineWidth(3.3)
    g.move(to: point(265, 220))
    g.addCurve(to: point(434, 220), control1: point(303, 208), control2: point(380, 209))
    g.strokePath()
    g.addLines(between: [point(418, 206), point(434, 220), point(415, 230)])
    g.strokePath()
    label("Drag Foldy into Applications to install.", 350, 360, 20, navy, .semibold)

    if preview {
        for (name, x, icon) in [("Foldy", 166, appIcon), ("Applications", 534, applications)] {
            icon.draw(in: CGRect(x: x - 62, y: 424 - 217 - 62, width: 124, height: 124))
            label(name, Double(x), 297, 14, 0x18191a, .regular)
        }
    }
    try bitmap.representation(using: .png, properties: [:])!
        .write(to: output.appendingPathComponent(filename))
}

try render("paper.png", scale: 1)
try render("paper@2x.png", scale: 2)
try render("preview.png", scale: 1, preview: true)
