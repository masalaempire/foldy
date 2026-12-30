import AppKit
import PaperCore

extension Ink {
  // Map the original paper texture into this facet's view. Clipping to
  // the facet is already active, so ink follows a crease as it bends.
  func lettering(_ strokes: [InkStroke], on face: Face, back: Bool, sheet: Sheet) {
    guard !strokes.isEmpty else { return }
    let cam = sheet.camera
    let plane = face.plane
    func project(_ v: V) -> V {
      sheet.center + cam.vector(plane.point(face.localCoordinate(at: v))).xy2 * sheet.scale
    }
    let o = project(.zero)
    let a = project(V(1, 0)) - o
    let b = project(V(0, 1)) - o
    guard abs(a.normal.dot(b)) > 1e-7 else { return }
    saved {
      g.concatenate(CGAffineTransform(a: a.x, b: a.y, c: b.x, d: b.y, tx: o.x, ty: o.y))
      g.setLineCap(.round)
      g.setLineJoin(.round)
      for stroke in strokes where stroke.back == back {
        let p = stroke.points
        guard let start = p.first, let end = p.last else { continue }
        let path = CGMutablePath()
        path.move(to: start.cg)
        for i in 1..<p.count {
          path.addQuadCurve(to: ((p[i - 1] + p[i]) * 0.5).cg, control: p[i - 1].cg)
        }
        path.addLine(to: (p.count > 1 ? end : start + V(0.001, 0)).cg)
        // A faint absorbent edge around a denser felt-tip core.
        for (width, alpha) in [(2.0, 0.16), (1.63, 0.95)] {
          g.addPath(path)
          g.setStrokeColor(NSColor(rgb: 0x191821, alpha).cgColor)
          g.setLineWidth(width)
          g.strokePath()
        }
      }
    }
  }

  func marker(_ pen: Marker, hover: Marker.Part?) {
    let lifting = pen.held == .barrel && !pen.writes
    func placed(_ body: Marker.Body, render: () -> Void) {
      saved {
        g.translateBy(x: body.center.x, y: body.center.y)
        g.rotate(by: body.angle)
        render()
      }
    }
    func drawBarrel() {
      placed(pen.barrel) {
        markerBarrel(raised: lifting, writing: pen.writes, highlight: hover == .barrel)
      }
    }
    func drawCap() {
      placed(pen.cap) {
        markerCap(raised: pen.held == .cap || (pen.capped && lifting), highlight: hover == .cap)
      }
    }
    if !pen.capped && pen.held == .barrel {
      drawCap()
      drawBarrel()
    } else {
      drawBarrel()
      drawCap()
    }
    if pen.nearTip && !pen.writes && pen.held != nil {
      saved {
        g.setStrokeColor(NSColor(rgb: 0x7ed1ff, 0.95).cgColor)
        g.setLineWidth(1.6)
        g.strokeEllipse(in: CGRect(x: pen.tip.x - 21, y: pen.tip.y - 21, width: 42, height: 42))
      }
    }
  }

  private func tube(_ path: CGPath, colors: [Int], edge: Double = 0.6) {
    let r = path.boundingBoxOfPath
    saved {
      g.addPath(path)
      g.clip()
      gradient(colors.map { NSColor(rgb: $0) }, V(r.midX, r.minY), V(r.midX, r.maxY))
    }
    if edge > 0 {
      g.addPath(path)
      g.setLineWidth(edge)
      g.setStrokeColor(NSColor.black.withAlphaComponent(0.47).cgColor)
      g.strokePath()
    }
  }
  private func rounded(
    _ x: Double, _ y: Double, _ width: Double, _ height: Double, _ radius: Double
  ) -> CGPath {
    CGPath(
      roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerWidth: radius,
      cornerHeight: radius, transform: nil)
  }
  private var plastic: [Int] {
    [0x09090b, 0x202024, 0x0e0e11, 0x17171b, 0x28282d, 0x55555a, 0x252529, 0x121215]
  }
  private func objectShadow(_ path: CGPath, raised: Bool) {
    saved {
      g.setShadow(
        offset: CGSize(width: raised ? 7 : 3, height: raised ? -10 : -4), blur: raised ? 12 : 5,
        color: NSColor.black.withAlphaComponent(0.44).cgColor)
      g.addPath(path)
      g.setFillColor(NSColor(rgb: 0x141419).cgColor)
      g.fillPath()
    }
  }

  private func markerBarrel(raised: Bool, writing: Bool, highlight: Bool) {
    let body = rounded(-76, -12.8, 183, 25.6, 5.5)
    let tail = rounded(100, -12.6, 11, 25.2, 4)
    let grip = polygon([
      V(-105, -3.5), V(-99, -6), V(-82, -8.8), V(-78, -11.7), V(-69, -11.7), V(-69, 11.7),
      V(-78, 11.7), V(-82, 8.8), V(-99, 6), V(-105, 3.5),
    ])
    let silhouette = CGMutablePath()
    for part in [body, tail, grip] { silhouette.addPath(part) }
    objectShadow(silhouette, raised: raised || writing)
    // Tapered felt with contact at local x = -114.
    let nib = CGMutablePath()
    nib.move(to: CGPoint(x: -103, y: 3.2))
    nib.addLine(to: CGPoint(x: -109, y: 2.75))
    nib.addCurve(
      to: CGPoint(x: -114, y: 0), control1: CGPoint(x: -112, y: 2.4),
      control2: CGPoint(x: -114, y: 1.1))
    nib.addCurve(
      to: CGPoint(x: -109, y: -2.75), control1: CGPoint(x: -114, y: -1.1),
      control2: CGPoint(x: -112, y: -2.4))
    nib.addLine(to: CGPoint(x: -103, y: -3.2))
    nib.closeSubpath()
    tube(nib, colors: [0x15151b, 0x292631, 0x39353d, 0x14141b])
    tube(grip, colors: plastic)
    tube(rounded(-105, -4.6, 3.3, 9.2, 0.9), colors: plastic)
    tube(rounded(-84, -9.4, 3.4, 18.8, 1), colors: plastic)
    tube(rounded(-79, -12.4, 5, 24.8, 1.6), colors: plastic)
    tube(tail, colors: plastic)
    tube(
      body,
      colors: [0x868380, 0xbdbcb9, 0xd1d0cc, 0xdededa, 0xe8e7e4, 0xf9f9f7, 0xe2e1de, 0xb3b2ae])
    line(V(-71, 10), V(101, 10), .white.withAlphaComponent(highlight ? 0.95 : 0.58), 0.85)
    line(V(101, -12), V(101, 12), NSColor(rgb: 0x716e6a, 0.5), 0.7)
    line(V(102, -12), V(102, 12), .white.withAlphaComponent(0.5), 0.6)
    let black = NSColor(rgb: 0x1a191e)
    // Printed barrel label.
    saved {
      let face =
        NSFont(name: "SnellRoundhand-Black", size: 20) ?? NSFont(
          name: "Helvetica-BoldOblique", size: 18) ?? NSFont.boldSystemFont(ofSize: 17)
      let attrs: [NSAttributedString.Key: Any] = [
        .font: face, .foregroundColor: black, .kern: -0.65,
      ]
      let name = "Sharpie" as NSString
      let measured = name.size(withAttributes: attrs)
      g.translateBy(x: -36, y: 1.4)
      g.scaleBy(x: 74 / measured.width, y: 0.88)
      name.draw(at: CGPoint(x: 0, y: -measured.height / 2), withAttributes: attrs)
    }
    label("®", V(39, 5), size: 5.4, color: black, weight: .bold)
    line(V(-29, -6.5), V(28, -5.1), black, 0.75)
    line(V(46, -6), V(46, 6), black.withAlphaComponent(0.6), 0.55)
    label("FINE POINT", V(52, 2.6), size: 6.7, color: black, weight: .heavy)
    label("PERMANENT", V(52, -4.4), size: 5.4, color: black, weight: .medium)
    let pictogram = polygon([V(-63, 0), V(-57, -2.4), V(-52, -3), V(-52, 3), V(-57, 2.4)])
    g.setFillColor(black.cgColor)
    g.addPath(pictogram)
    g.fillPath()
    line(V(-64, 0), V(-60, 0), black, 1.5)
    line(V(-50, -3), V(-50, 3), black, 1.9)
  }

  private func markerCap(raised: Bool, highlight: Bool) {
    let shell = CGMutablePath()
    shell.move(to: CGPoint(x: 34, y: -14.2))
    shell.addLine(to: CGPoint(x: -29, y: -12.4))
    shell.addQuadCurve(to: CGPoint(x: -35, y: -6), control: CGPoint(x: -35, y: -12.3))
    shell.addLine(to: CGPoint(x: -35, y: 6))
    shell.addQuadCurve(to: CGPoint(x: -29, y: 12.4), control: CGPoint(x: -35, y: 12.3))
    shell.addLine(to: CGPoint(x: 34, y: 14.2))
    shell.closeSubpath()
    objectShadow(shell, raised: raised)
    tube(shell, colors: plastic)
    for x in [-31.0, -28] {
      line(V(x, -11), V(x, 11), NSColor.black.withAlphaComponent(0.56), 0.9)
      line(V(x + 0.7, -11), V(x + 0.7, 11), NSColor.white.withAlphaComponent(0.16), 0.5)
    }
    tube(rounded(31, -14.6, 4, 29.2, 1), colors: plastic)
    line(V(34, -13), V(34, 13), NSColor.white.withAlphaComponent(0.32), 0.6)
    let clip = CGMutablePath()
    clip.move(to: CGPoint(x: -27, y: 8))
    clip.addLine(to: CGPoint(x: -23, y: 16))
    clip.addLine(to: CGPoint(x: 28, y: 17.3))
    clip.addQuadCurve(to: CGPoint(x: 30, y: 11.2), control: CGPoint(x: 32, y: 17.3))
    clip.addLine(to: CGPoint(x: 25, y: 11.5))
    clip.addLine(to: CGPoint(x: 23, y: 13))
    clip.addLine(to: CGPoint(x: -16, y: 12))
    clip.addLine(to: CGPoint(x: -19, y: 8))
    clip.closeSubpath()
    tube(clip, colors: [0x101015, 0x2e2e34, 0x16161a, 0x46464c])
    line(V(-22, 15.5), V(28, 16.8), .white.withAlphaComponent(highlight ? 0.87 : 0.42), 0.8)
    line(V(-25, 6.4), V(28, 7), .white.withAlphaComponent(highlight ? 0.42 : 0.2), 0.8)
    line(V(-26, -9.7), V(28, -11), .white.withAlphaComponent(0.09), 0.75)
  }
}
