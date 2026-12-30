import AppKit
import PaperCore

/// A floating panel inside the transparent desk. It never becomes key or
/// takes focus away from the sheet and its lid sensor.
struct FoldPreview {
  var sheet: Sheet
  let detail: String
  let accent: NSColor

  init(sheet: Sheet, plan: Bend) {
    self.sheet = sheet
    self.sheet.faces = plan.finish(.pi)
    detail = plan.underneath ? "Under" : "Over"
    accent = NSColor(rgb: plan.underneath ? 0xffc18e : 0xaedbff)
  }

  static func frame(in bounds: CGRect, origin: V?) -> CGRect {
    let width = min(238, max(176, bounds.width * 0.19))
    let height = min(220, width * 0.94)
    let right = bounds.maxX - width - 22
    let top = bounds.maxY - height - 22
    return CGRect(
      x: min(right, max(22, origin?.x ?? right)),
      y: min(top, max(77, origin?.y ?? top)), width: width, height: height)
  }

  func fitted(in rect: CGRect) -> Sheet {
    var result = sheet
    let points = sheet.points
    let middle = points.centerOfBounds
    let w = points.map { abs($0.x - middle.x) * 2 }.max() ?? 1
    let h = points.map { abs($0.y - middle.y) * 2 }.max() ?? 1
    result.scale = min(rect.width / max(1, w), rect.height / max(1, h))
    result.center = V(rect.midX, rect.midY) - middle * result.scale
    return result
  }
}

extension Ink {
  func preview(_ preview: FoldPreview, in rect: CGRect) {
    card(rect, radius: 18)
    let y = rect.maxY - 20
    let grip = NSColor.white.withAlphaComponent(0.4)
    saved {
      g.setFillColor(grip.cgColor)
      for dx in [14.0, 18.0] {
        for dy in [-4.0, 0, 4] {
          g.fillEllipse(in: CGRect(x: rect.minX + dx, y: y + dy - 1, width: 2, height: 2))
        }
      }
    }
    label("Fold preview", V(rect.minX + 29, y), size: 12.5, weight: .semibold)
    label(preview.detail, V(rect.maxX - 33, y), size: 11.5, color: preview.accent, centered: true)
    let stage = CGRect(
      x: rect.minX + 7, y: rect.minY + 7, width: rect.width - 14, height: rect.height - 45)
    saved {
      g.addPath(CGPath(roundedRect: stage, cornerWidth: 12, cornerHeight: 12, transform: nil))
      g.clip()
      gradient(
        [NSColor(rgb: 0x555961), NSColor(rgb: 0x36383f)],
        V(stage.minX, stage.maxY), V(stage.maxX, stage.minY))
      draw(preview.fitted(in: stage.insetBy(dx: 14, dy: 13)))
    }
  }
}
