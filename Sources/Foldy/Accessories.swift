import AppKit
import PaperCore

extension Ink {
  func label(
    _ text: String, _ p: V, size: Double = 13, color: NSColor = .white,
    weight: NSFont.Weight = .medium, centered: Bool = false, mono: Bool = false
  ) {
    let font =
      mono
      ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
      : NSFont.systemFont(ofSize: size, weight: weight)
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    let s = text.size(withAttributes: attributes)
    text.draw(
      at: CGPoint(x: p.x - (centered ? s.width * 0.5 : 0), y: p.y - s.height * 0.5),
      withAttributes: attributes)
  }

  func card(_ r: CGRect, radius: Double) {
    let path = CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
    saved {
      g.setShadow(
        offset: CGSize(width: 0, height: -3), blur: 12,
        color: NSColor.black.withAlphaComponent(0.3).cgColor)
      g.setFillColor(NSColor(rgb: 0x232326, 0.94).cgColor)
      g.addPath(path)
      g.fillPath()
    }
    g.setStrokeColor(NSColor.white.withAlphaComponent(0.25).cgColor)
    g.setLineWidth(0.8)
    g.addPath(path)
    g.strokePath()
  }

  func status(_ r: CGRect, angle: Double?, message: String, guide: Bool) {
    card(r, radius: r.height / 2)
    let x = r.minX + 24
    let y = r.midY
    let tint = angle == nil ? NSColor(rgb: 0xffbd80) : NSColor(rgb: 0xbfe3fd)
    saved {
      g.setLineCap(.round)
      let hinge = V(x - 5, y - 4)
      line(hinge, hinge + V(13, 0), tint, 1.6)
      line(hinge, hinge + V(11, 0).rotated((angle ?? 100) * .pi / 180), tint, 1.6)
    }
    label(angle.map { "\(Int($0))°" } ?? "–", V(x + 14, y), size: 12, color: tint, mono: true)
    let dim = NSColor.white.withAlphaComponent(0.26)
    line(V(x + 51, y - 7), V(x + 51, y + 7), dim)
    label(message, V(x + 65, y), size: 12.5)
    g.setStrokeColor(NSColor.white.withAlphaComponent(0.65).cgColor)
    g.setLineWidth(1)
    g.strokeEllipse(in: CGRect(x: r.maxX - 29, y: y - 7.5, width: 15, height: 15))
    label(guide ? "×" : "?", V(r.maxX - 21.5, y + 0.2), size: 11.5, centered: true)
  }

  func help(_ r: CGRect) {
    card(r, radius: 21)
    let x = r.minX + 23
    label("Folding paper", V(x, r.maxY - 28), size: 17, weight: .semibold)
    label("Shift-drag a crease, then check the fold preview.", V(x, r.maxY - 55), size: 13)
    label("Reopen before the timer ends to return to flat.", V(x, r.maxY - 74), size: 13)
    let rows = [
      ("Orbit in 3D", "Drag"), ("Draw a crease", "Shift-drag or Shift-click twice"),
      ("Lock a partial bend", "Hold still 3s + 3s timer"),
      ("Airplane tour / square", "P / S"), ("Switch sheets", "Tab"),
      ("Pick front / back flap", "Click tip / Option-click"), ("Flap / all layers", "T"),
      ("Fold over / underneath", "B"),
      ("Draw without snapping", "Hold Option"), ("Cancel crease", "Esc"),
      ("Move", "Right-drag or Space + drag"),
      ("Rotate", "Scroll or twist"), ("Zoom", "Pinch or ⌘ + / −"), ("Flip paper over", "F"),
      ("Unfold and keep crease", "U"), ("Undo", "⌘ Z"), ("Center and fit", "⌘ 0"),
      ("Marker", "Pull cap, then drag to write"),
      ("Lift tip / reset marker", "Space / M"),
      ("New sheet / discard", "Click stack / bin"),
    ]
    let tint = NSColor(rgb: 0xbfe3fd)
    for (i, row) in rows.enumerated() {
      let y = r.maxY - 110 - Double(i) * 21
      label(row.0, V(x, y), size: 13, color: .white.withAlphaComponent(0.78))
      label(row.1, V(x + 179, y), size: 13, color: tint)
    }
  }

  func stack(at p: V, hover: Bool) {
    saved {
      g.translateBy(x: p.x, y: p.y)
      g.rotate(by: -0.115)
      for i in 0...6 {
        saved {
          g.translateBy(x: 0, y: Double(i) * 1.08 - 5)
          if i == 6 && hover {
            g.translateBy(x: -4, y: 6)
            g.rotate(by: 0.14)
          }
          let path = CGPath(rect: CGRect(x: -21, y: -28, width: 42, height: 56), transform: nil)
          shade(path, i == 0 ? 0.34 : 0.16, i == 0 ? 9 : 1.8, CGSize(width: 1, height: -2))
          g.addPath(path)
          g.clip()
          gradient([NSColor(rgb: 0xffffff), NSColor(rgb: 0xeae7df)], V(-18, 30), V(18, -30))
          if i == 6 {
            let plus = NSColor(rgb: 0x6e767e)
            g.setLineCap(.round)
            line(V(-6, 0), V(6, 0), plus, 1.5)
            line(V(0, -6), V(0, 6), plus, 1.5)
          }
        }
      }
    }
  }

  func basket(at p: V, hover: Bool, full: Bool) {
    saved {
      g.translateBy(x: p.x, y: p.y)
      if hover { g.scaleBy(x: 1.12, y: 1.12) }
      let body = CGMutablePath()
      body.move(to: CGPoint(x: -22, y: 17))
      body.addLine(to: CGPoint(x: -16, y: -21))
      body.addCurve(
        to: CGPoint(x: 16, y: -21), control1: CGPoint(x: -12, y: -27),
        control2: CGPoint(x: 12, y: -27))
      body.addLine(to: CGPoint(x: 22, y: 17))
      body.closeSubpath()
      let gray = NSColor(rgb: hover ? 0xc86543 : 0x707880)
      saved {
        g.setShadow(
          offset: CGSize(width: 1, height: -3), blur: 6,
          color: NSColor.black.withAlphaComponent(0.4).cgColor)
        g.addPath(body)
        g.setFillColor(gray.withAlphaComponent(0.64).cgColor)
        g.fillPath()
      }
      saved {
        g.addPath(body)
        g.clip()
        gradient(
          [gray, NSColor(rgb: 0xe7ebed, 0.78), NSColor(rgb: 0xb0b6bc, 0.7), gray], V(-21, 0),
          V(20, 0))
        for i in -8...8 {
          let x = Double(i) * 5
          line(V(x - 10, -23), V(x + 10, 18), NSColor.black.withAlphaComponent(0.42), 0.85)
          line(V(x + 10, -23), V(x - 10, 18), NSColor.white.withAlphaComponent(0.74), 1)
        }
      }
      let rim = CGRect(x: -22, y: 11, width: 44, height: 12)
      g.setFillColor(NSColor(rgb: 0x505359).cgColor)
      g.fillEllipse(in: rim)
      g.setStrokeColor(NSColor(rgb: 0xd5dadf).cgColor)
      g.setLineWidth(2.4)
      g.strokeEllipse(in: rim)
      if full {
        let wad = polygon([
          V(-15, 16), V(-13, 23), V(-6, 25), V(2, 21), V(7, 26), V(15, 22), V(14, 16), V(3, 14),
        ])
        g.setFillColor(NSColor(rgb: 0xf6f3e9).cgColor)
        g.addPath(wad)
        g.fillPath()
        line(V(-12, 23), V(-1, 16), .lightGray)
        line(V(2, 21), V(7, 16), .lightGray)
      }
    }
  }
}

extension Ink {
  func countdown(_ seconds: Double, at p: V) {
    let circle = CGRect(x: p.x - 22, y: p.y - 22, width: 44, height: 44)
    card(circle, radius: 22)
    saved {
      g.setStrokeColor(NSColor.white.withAlphaComponent(0.16).cgColor)
      g.setLineWidth(2.7)
      g.strokeEllipse(in: circle.insetBy(dx: 4, dy: 4))
      g.setStrokeColor(NSColor(rgb: 0x9addff).cgColor)
      g.setLineCap(.round)
      let start = Double.pi / 2
      g.addArc(
        center: p.cg, radius: 18, startAngle: start,
        endAngle: start - Double.pi * 2 * seconds / Stroke.countdownTime, clockwise: true)
      g.strokePath()
      label(String(Int(ceil(seconds))), p, size: 17, weight: .semibold, centered: true, mono: true)
    }
  }
}
