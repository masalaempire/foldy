import AppKit
import PaperCore

extension AirplaneStep {
  var title: String {
    switch self {
    case .orbit: return "Look around the paper"
    case .reset: return "Return to the front"
    case .center: return "Find the center"
    case .open: return "Keep the center line"
    case .leftCorner: return "Fold the left corner"
    case .rightCorner: return "Fold the right corner"
    case .leftNose: return "Narrow the left edge"
    case .rightNose: return "Narrow the right edge"
    case .leftWing: return "Raise the left wing"
    case .rightWing: return "Raise the right wing"
    case .spine: return "Close the body"
    case .inspect: return "Reveal the wings"
    case .complete: return "Decorate your plane"
    }
  }
}

struct TourPrompt {
  let keys: [String]
  let text: String
  init(_ keys: [String], _ text: String) {
    self.keys = keys
    self.text = text
  }
}

enum AirplaneTour {
  static let shownKey = "didShowAirplaneTour"
  static func card(in bounds: CGRect) -> CGRect {
    CGRect(x: 20, y: bounds.height - 228, width: 274, height: 208)
  }
  static func button(in bounds: CGRect) -> CGRect {
    let r = card(in: bounds)
    return CGRect(x: r.minX + 10, y: r.minY + 6, width: 118, height: 31)
  }
  static func restart(in bounds: CGRect) -> CGRect {
    let r = card(in: bounds)
    return CGRect(x: r.maxX - 104, y: r.minY + 6, width: 96, height: 31)
  }
  static func position(_ sheet: inout Sheet, in bounds: CGRect) {
    let width = max(180, bounds.width - 350)
    let work = CGRect(x: 302, y: 85, width: width, height: max(150, bounds.height - 150))
    let pts = sheet.points
    let center = pts.centerOfBounds
    let w = pts.map { abs($0.x - center.x) * 2 }.max() ?? 210
    let h = pts.map { abs($0.y - center.y) * 2 }.max() ?? 297
    sheet.scale = min(work.width / max(210, w), work.height / max(297, h))
    sheet.center = V(work.midX, work.midY) - center * sheet.scale
  }
}

extension Ink {
  func tourTarget(_ a: V, _ b: V) {
    saved {
      let blue = NSColor(rgb: 0x1479c9)
      line(a, b, .white.withAlphaComponent(0.92), 4)
      g.setLineDash(phase: 0, lengths: [7, 5])
      line(a, b, blue, 2)
      g.setLineDash(phase: 0, lengths: [])
      for p in [a, b] {
        let halo = CGRect(x: p.x - 12, y: p.y - 12, width: 24, height: 24)
        g.setFillColor(blue.withAlphaComponent(0.21).cgColor)
        g.fillEllipse(in: halo)
        g.setFillColor(blue.cgColor)
        g.fillEllipse(in: halo.insetBy(dx: 4, dy: 4))
        g.setStrokeColor(NSColor.white.cgColor)
        g.setLineWidth(2)
        g.strokeEllipse(in: halo.insetBy(dx: 4, dy: 4))
        g.setFillColor(NSColor.white.cgColor)
        g.fillEllipse(in: halo.insetBy(dx: 9, dy: 9))
      }
    }
  }

  func tourCard(
    in bounds: CGRect, step: AirplaneStep, prompt: TourPrompt, hover: Bool, restartHover: Bool
  ) {
    let r = AirplaneTour.card(in: bounds)
    let x = r.minX + 18
    let y = r.maxY
    let accent = NSColor(rgb: 0xaedaff)
    let muted = NSColor.white.withAlphaComponent(0.69)
    card(r, radius: 19)
    saved {
      let tip = V(x + 19, y - 16)
      let tail = V(x - 1, y - 24)
      g.setLineJoin(.round)
      g.addPath(polygon([tail, tip, V(x + 12, y - 34), V(x + 7, y - 28)]))
      g.setFillColor(accent.cgColor)
      g.fillPath()
      line(V(x + 7, y - 28), tip, NSColor(rgb: 0x38536a), 1)
    }
    label("Paper airplane", V(x + 27, y - 25), size: 12, color: accent, weight: .semibold)
    let total = AirplaneStep.complete.rawValue
    let count = min(step.rawValue + 1, total)
    label(
      "\(count) / \(total)", V(r.maxX - 39, y - 25), size: 11.5, color: muted, centered: true,
      mono: true)
    let width = (r.width - 36) / Double(total)
    for i in 0..<total {
      let start = V(x + Double(i) * width, y - 45)
      line(
        start, start + V(width - 3, 0), i < count ? accent : NSColor.white.withAlphaComponent(0.16),
        2.5)
    }
    label(step.title, V(x, y - 68), size: 17, weight: .semibold)
    var keyX = x
    for key in prompt.keys {
      let size = key.size(withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold)])
      let w = max(26, ceil(size.width) + 17)
      let cap = CGRect(x: keyX, y: y - 112, width: w, height: 24)
      let path = CGPath(roundedRect: cap, cornerWidth: 6, cornerHeight: 6, transform: nil)
      g.addPath(path)
      g.setFillColor(accent.withAlphaComponent(0.14).cgColor)
      g.fillPath()
      g.addPath(path)
      g.setStrokeColor(accent.withAlphaComponent(0.38).cgColor)
      g.setLineWidth(0.8)
      g.strokePath()
      label(key, V(cap.midX, cap.midY), size: 12, color: accent, weight: .semibold, centered: true)
      keyX += w + 6
    }
    let style = NSMutableParagraphStyle()
    style.lineSpacing = 2
    let attrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 13),
      .foregroundColor: NSColor.white.withAlphaComponent(0.94), .paragraphStyle: style,
    ]
    let desc = NSAttributedString(string: prompt.text, attributes: attrs)
    let box = desc.boundingRect(
      with: CGSize(width: r.width - 36, height: 100),
      options: [.usesLineFragmentOrigin, .usesFontLeading])
    desc.draw(
      with: CGRect(
        x: x, y: y - 122 - ceil(box.height), width: r.width - 36, height: ceil(box.height)),
      options: [.usesLineFragmentOrigin, .usesFontLeading])
    let done = step == .complete
    label(
      done ? "Keep plane  ↵" : "Exit tour  ⎋", V(x, r.minY + 21), size: 12,
      color: hover || done ? accent : muted)
    if !done {
      label(
        "P to restart", V(r.maxX - 85, r.minY + 21), size: 11.5,
        color: restartHover ? accent : muted)
    }
  }
}
