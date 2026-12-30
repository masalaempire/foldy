import Accelerate
import AppKit
import PaperCore
import simd

/// Lighting lives in camera coordinates. Positive Y points up, and the
/// light vector points from the paper towards the upper-left light source.
enum Lighting {
  static let ray = P(-0.30, 0.38, 1)
  static let sun = simd_normalize(ray)

  // All projected faces must wind the same way. A tilted panel can change
  // winding in the light's projection before it changes in the camera's.
  static func append(_ points: [V], to path: CGMutablePath) {
    guard points.count > 2 else { return }
    let area = points.edges.reduce(0) { $0 + $1.a.normal.dot($1.b) }
    guard abs(area) > 1e-6 else { return }
    let ordered = area < 0 ? Array(points.reversed()) : points
    path.addLines(between: ordered.map(\.cg))
    path.closeSubpath()
  }

  /// Clip at the receiving plane before projecting, so the portion of a
  /// flap tucked underneath cannot darken the surface above it.
  static func projected(_ caster: Panel, onto receiver: Panel) -> [V] {
    let n = receiver.normal.z < 0 ? -receiver.normal : receiver.normal
    let incidence = simd_dot(ray, n)
    guard incidence > 0.12 else { return [] }
    let origin = receiver.vertices[0]
    let verts = caster.vertices
    let depths = verts.map { simd_dot($0 - origin, n) / incidence }
    guard depths.contains(where: { $0 > 1e-5 }) else { return [] }
    var result = [V]()
    for i in verts.indices {
      let j = (i + 1) % verts.count
      let a = depths[i]
      let b = depths[j]
      if a >= 0 { result.append((verts[i] - ray * a).xy2) }
      if a * b < 0 { result.append((verts[i] + (verts[j] - verts[i]) * (a / (a - b))).xy2) }
    }
    return result
  }
}

extension Ink {
  /// Integrate a small area light in a single grayscale mask. Each sample
  /// fills the union of all panels once, even at overlapping folded edges.
  func groundShadow(_ panels: [Panel], sheet: Sheet, lift: Double) {
    let vertices = panels.flatMap(\.vertices)
    guard let first = vertices.first else { return }
    let scale = sheet.scale
    let low = vertices.reduce(first.z) { min($0, $1.z) }
    let range = (vertices.reduce(first.z) { max($0, $1.z) } - low) * scale
    let height = 11 + lift * 21
    let slope = Lighting.ray.xy2
    func cast(_ p: P, _ direction: V) -> V {
      sheet.center + p.xy2 * scale - direction * ((p.z - low) * scale + height)
    }
    let footprint = vertices.map { cast($0, slope) }
    var rect = CGRect(origin: footprint[0].cg, size: .zero)
    for p in footprint { rect = rect.union(CGRect(origin: p.cg, size: .zero)) }
    let padding = 30 + (range + height) * 0.09
    rect =
      rect.insetBy(dx: -padding, dy: -padding).intersection(
        g.boundingBoxOfClipPath.insetBy(dx: -30, dy: -30)
      ).integral
    guard !rect.isEmpty else { return }
    let resolution = min(0.5, 960 / max(rect.width, rect.height))
    let w = Int(ceil(rect.width * resolution))
    let h = Int(ceil(rect.height * resolution))
    guard w > 0, h > 0,
      let mask = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
      let data = mask.data
    else { return }
    mask.scaleBy(x: Double(w) / rect.width, y: Double(h) / rect.height)
    mask.translateBy(x: -rect.minX, y: -rect.minY)
    let count = range > 25 ? 12 : 1
    mask.setBlendMode(.plusLighter)
    mask.setFillColor(gray: 1, alpha: 1 / Double(count))
    for i in 0..<count {
      let r = count == 1 ? 0 : 0.077 * sqrt((Double(i) + 0.5) / Double(count))
      let dir = slope + V(r, 0).rotated(Double(i) * 2.399963)
      let path = CGMutablePath()
      for panel in panels { Lighting.append(panel.vertices.map { cast($0, dir) }, to: path) }
      mask.addPath(path)
      mask.fillPath()
    }
    let stride = mask.bytesPerRow
    let scratch = UnsafeMutableRawPointer.allocate(byteCount: stride * h, alignment: 64)
    defer { scratch.deallocate() }
    var src = vImage_Buffer(data: data, height: UInt(h), width: UInt(w), rowBytes: stride)
    var dst = vImage_Buffer(data: scratch, height: UInt(h), width: UInt(w), rowBytes: stride)
    let kernel = UInt32(max(1, Int((4 + lift * 6 + min(8, range * 0.013)) * resolution))) * 2 + 1
    for _ in 0..<2 {
      guard
        vImageBoxConvolve_Planar8(
          &src, &dst, nil, 0, 0, kernel, kernel, 0, vImage_Flags(kvImageEdgeExtend))
          == kvImageNoError
      else { return }
      swap(&src, &dst)
    }
    guard let image = mask.makeImage() else { return }
    saved {
      g.clip(to: rect, mask: image)
      g.setFillColor(NSColor.black.withAlphaComponent(0.29 - 0.06 * lift).cgColor)
      g.fill(rect)
    }
  }

  func surfaceShadow(_ panels: [Panel], index: Int, sheet: Sheet) {
    guard panels.count > 1, panels.count <= 120 else { return }
    let receiver = panels[index]
    let shadow = CGMutablePath()
    let contact = CGMutablePath()
    func screen(_ point: V) -> V { sheet.center + point * sheet.scale }
    for (i, caster) in panels.enumerated() where i != index {
      if receiver.face.plane.parallelPlane(caster.face.plane) {
        if i > index && caster.bounds.insetBy(dx: -2, dy: -2).intersects(receiver.bounds) {
          Lighting.append(caster.points.map { screen($0) - Lighting.ray.xy2 * 3 }, to: contact)
        }
      } else {
        let shape = Lighting.projected(caster, onto: receiver)
        if !shape.isEmpty { Lighting.append(shape.map(screen), to: shadow) }
      }
    }
    if !contact.isEmpty {
      g.addPath(contact)
      g.setFillColor(NSColor(rgb: 0x443d30, 0.13).cgColor)
      g.fillPath()
    }
    if !shadow.isEmpty {
      saved {
        g.setShadow(offset: .zero, blur: 7, color: NSColor.black.withAlphaComponent(0.42).cgColor)
        g.addPath(shadow)
        g.setFillColor(NSColor(rgb: 0x393341, 0.16).cgColor)
        g.fillPath()
      }
    }
  }
}
