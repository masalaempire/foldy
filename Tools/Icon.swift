import AppKit

// A folded white paper swallow on a blue enamel tile.
let output = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let size = base * scale
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    let g = context.cgContext
    g.scaleBy(x: Double(size) / 1024, y: Double(size) / 1024)
    func rgb(_ value: Int) -> CGColor {
      CGColor(
        red: Double(value >> 16) / 255, green: Double((value >> 8) & 255) / 255,
        blue: Double(value & 255) / 255, alpha: 1)
    }
    func fill(_ path: CGPath, _ top: Int, _ bottom: Int) {
      g.saveGState()
      g.addPath(path)
      g.clip()
      let r = path.boundingBox
      let gradient = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [rgb(top), rgb(bottom)] as CFArray,
        locations: nil)!
      g.drawLinearGradient(
        gradient, start: CGPoint(x: r.midX, y: r.maxY), end: CGPoint(x: r.midX, y: r.minY),
        options: [])
      g.restoreGState()
    }
    let tile = CGPath(
      roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 188,
      cornerHeight: 188, transform: nil)
    g.saveGState()
    g.setShadow(
      offset: CGSize(width: 0, height: -11), blur: 18, color: CGColor(gray: 0, alpha: 0.33))
    g.addPath(tile)
    g.setFillColor(rgb(0x0e5099))
    g.fillPath()
    g.restoreGState()
    fill(tile, 0x6dc5ff, 0x1451ba)
    g.addPath(tile)
    g.setLineWidth(5)
    g.setStrokeColor(CGColor(gray: 1, alpha: 0.3))
    g.strokePath()
    func facet(_ points: [(Int, Int)], _ top: Int, _ bottom: Int) {
      let path = CGMutablePath()
      path.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
      path.closeSubpath()
      fill(path, top, bottom)
    }
    g.setShadow(
      offset: CGSize(width: 0, height: -15), blur: 25,
      color: CGColor(red: 0.04, green: 0.12, blue: 0.4, alpha: 0.45))
    g.beginTransparencyLayer(auxiliaryInfo: nil)
    facet([(265, 716), (575, 513), (695, 416), (470, 421)], 0xf1f8ff, 0x819ac4)
    facet([(172, 524), (530, 480), (664, 358), (428, 384)], 0xf8fcff, 0xb5cfed)
    facet([(436, 426), (697, 574), (783, 602), (664, 358)], 0xfafcff, 0x97afcd)
    facet([(664, 358), (783, 602), (695, 531)], 0xbed2ec, 0xf0f5ff)
    facet([(783, 602), (861, 523), (748, 559)], 0xffffff, 0xd7e6fc)
    facet([(426, 384), (664, 358), (513, 238)], 0x7d9ec9, 0xe6f1ff)
    facet([(426, 384), (698, 304), (348, 814)], 0xffffff, 0xe4ecf6)
    facet([(426, 384), (698, 304), (517, 403)], 0xb7cdee, 0xfafcff)
    g.endTransparencyLayer()
    let name = "icon_\(base)x\(base)" + (scale == 2 ? "@2x" : "") + ".png"
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: output.appendingPathComponent(name))
  }
}
