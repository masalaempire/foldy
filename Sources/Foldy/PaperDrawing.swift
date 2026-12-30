import AppKit
import PaperCore
import simd

extension NSColor {
  convenience init(rgb: Int, _ alpha: Double = 1) {
    self.init(
      srgbRed: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255,
      blue: Double(rgb & 255) / 255, alpha: alpha)
  }
}

struct Ink {
  let g: CGContext
  func saved(_ draw: () -> Void) {
    g.saveGState()
    draw()
    g.restoreGState()
  }
  func line(_ a: V, _ b: V, _ color: NSColor, _ width: Double = 1) {
    g.setStrokeColor(color.cgColor)
    g.setLineWidth(width)
    g.move(to: a.cg)
    g.addLine(to: b.cg)
    g.strokePath()
  }
  func polygon(_ points: [V]) -> CGPath {
    let path = CGMutablePath()
    path.addLines(between: points.map(\.cg))
    path.closeSubpath()
    return path
  }
  func gradient(_ colors: [NSColor], _ a: V, _ b: V) {
    guard (a - b).length > 0.001 else { return }
    let gradient = CGGradient(
      colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray,
      locations: nil)!
    g.drawLinearGradient(
      gradient, start: a.cg, end: b.cg,
      options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
  }
  func shade(_ path: CGPath, _ alpha: Double, _ blur: Double, _ offset: CGSize) {
    saved {
      g.setShadow(
        offset: offset, blur: blur, color: NSColor.black.withAlphaComponent(alpha).cgColor)
      g.addPath(path)
      g.setFillColor(NSColor(rgb: 0xbcbab4).cgColor)
      g.fillPath()
    }
  }
  static let grain: CGImage = {
    let size = 384
    var seed: UInt64 = 71
    var data = [UInt8]()
    for _ in 0..<(size * size) {
      seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      data.append(UInt8(truncatingIfNeeded: seed >> 32))
    }
    return CGImage(
      width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: size,
      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [],
      provider: CGDataProvider(data: Data(data) as CFData)!,
      decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
  }()

  func draw(
    _ sheet: Sheet, fold: Bend? = nil, angle: Double = 0, lifting: Double = 0,
    stroke: Segment? = nil, topOnly: Bool = false
  ) {
    let camera = sheet.camera
    let still = fold?.fixed ?? sheet.faces
    let moving = fold?.raised(angle) ?? []
    let panels = Panel.sorted(
      still.map { Panel($0, camera: camera, moving: false) }
        + moving.map { Panel($0, camera: camera, moving: true) })
    func xy(_ p: V) -> V { sheet.center + p * sheet.scale }
    let light = Lighting.sun
    groundShadow(panels, sheet: sheet, lift: lifting)
    for (i, panel) in panels.enumerated() {
      let face = panel.face
      let pts = panel.points.map(xy)
      let path = polygon(pts)
      let box = path.boundingBoxOfPath
      let rear = face.back != (panel.normal.z < 0)
      let normal = panel.normal.z < 0 ? -panel.normal : panel.normal
      let incidence = simd_dot(normal, light)
      if panel.points.area < 0.0001 {
        g.addPath(path)
        g.setLineWidth(1)
        g.setStrokeColor(NSColor(rgb: 0xc4bcae).cgColor)
        g.strokePath()
        continue
      }
      saved {
        g.addPath(path)
        g.clip()
        let a = V(box.minX, box.maxY)
        let b = V(box.maxX, box.minY)
        gradient(
          rear
            ? [NSColor(rgb: 0xf9f7f2), NSColor(rgb: 0xeeeae2), NSColor(rgb: 0xf4f1e9)]
            : [NSColor(rgb: 0xfffffe), NSColor(rgb: 0xfaf9f6), NSColor(rgb: 0xf1f0eb)], a, b)
        let shade = max(0, light.z - incidence) * 0.34
        g.setFillColor(NSColor(rgb: 0x352e29, shade).cgColor)
        g.fill(box)
        if let strokes = sheet.strokes { lettering(strokes, on: face, back: rear, sheet: sheet) }
        surfaceShadow(panels, index: i, sheet: sheet)
        if panel.moving && angle < 0.005 {
          g.setFillColor(NSColor(rgb: fold?.underneath == true ? 0xef9850 : 0x4a94cc, 0.22).cgColor)
          g.fill(box)
        }
        if let fold, let edge = fold.guide.first,
          panel.moving
            || (fold.basis.parallelPlane(face.plane) && face.crossing(fold.axis) != nil && !topOnly)
        {
          let start = sheet.project(edge.a, on: fold.basis)
          let end = sheet.project(edge.b, on: fold.basis)
          let n = (end - start).unit.normal
          let dir = (pts.centerOfBounds - start).dot(n) > 0 ? n : n * -1
          gradient(
            [NSColor(rgb: 0x493725, 0.14 + sin(angle) * 0.12), .clear], start,
            start + dir * (6 + sin(angle) * 14))
        }
        saved {
          g.setAlpha(0.042)
          g.draw(
            Self.grain, in: CGRect(x: sheet.center.x, y: sheet.center.y, width: 234, height: 234),
            byTiling: true)
        }
        for edge in face.scores {
          let p = sheet.project(edge.a, on: face.plane)
          let q = sheet.project(edge.b, on: face.plane)
          let n = (q - p).unit.normal
          let shift = n * (n.dot(light.xy2) > 0 ? 1.25 : -1.25)
          line(p, q, NSColor(rgb: 0x64533f, 0.09), 4)
          line(p + shift, q + shift, .white.withAlphaComponent(0.94), 1.9)
          line(p, q, NSColor(rgb: 0x584b37, 0.34), 1.05)
        }
        g.addPath(path)
        g.setStrokeColor(NSColor.white.withAlphaComponent(0.85).cgColor)
        g.setLineWidth(2.4)
        g.strokePath()
      }
      g.addPath(path)
      g.setStrokeColor(NSColor(rgb: 0x554937, 0.35).cgColor)
      g.setLineWidth(0.7)
      g.strokePath()
    }
    if let fold, angle < 0.005 {
      // Mark the selected material even when it sits under another layer.
      if topOnly {
        let selection = CGMutablePath()
        for panel in panels where panel.moving {
          let path = panel.points.map(xy)
          selection.addPath(
            polygon((panel.normal.z < 0) != panel.face.back ? Array(path.reversed()) : path))
        }
        g.addPath(selection)
        g.setFillColor(NSColor(rgb: fold.underneath ? 0xf28d34 : 0x308dd3, 0.18).cgColor)
        g.fillPath()
      }
      for span in fold.guide {
        guide(sheet.project(span.a, on: fold.basis), sheet.project(span.b, on: fold.basis))
      }
      if let span = fold.guide.max(by: { ($0.a - $0.b).length < ($1.a - $1.b).length }) {
        let p = sheet.project(span.midpoint, on: fold.basis)
        let n = camera.vector(fold.basis.vector(fold.axis.normal.xyz))
        saved {
          g.translateBy(x: p.x, y: p.y)
          g.rotate(by: atan2(n.y, n.x))
          g.setLineCap(.round)
          for i in 0..<(topOnly ? 1 : 2) {
            let x = Double(i) * 6
            line(V(x + 13, -5), V(x + 8, 0), NSColor(rgb: 0x2064a1), 1.9)
            line(V(x + 13, 5), V(x + 8, 0), NSColor(rgb: 0x2064a1), 1.9)
          }
        }
      }
    }
    if let stroke { guide(stroke.a, stroke.b) }
  }

  func guide(_ a: V, _ b: V) {
    saved {
      let blue = NSColor(rgb: 0x2064a1)
      line(a, b, .white.withAlphaComponent(0.7), 2)
      g.setLineDash(phase: 0, lengths: [5, 4])
      line(a, b, blue, 1.4)
      g.setLineDash(phase: 0, lengths: [])
      for p in [a, b] {
        let dot = CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7)
        g.setFillColor(NSColor.white.cgColor)
        g.fillEllipse(in: dot)
        g.setStrokeColor(blue.cgColor)
        g.setLineWidth(1.5)
        g.strokeEllipse(in: dot)
      }
    }
  }
}
