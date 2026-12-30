import Foundation
import PaperCore
import simd

/// Orthographic panel in camera space. Compare depths inside the actual
/// overlap, since the center of a long wing may lie behind its own root.
struct Panel {
  let face: Face
  let moving: Bool
  let vertices: [P]
  let points: [V]
  let bounds: CGRect
  let normal: P
  let depth: Double

  init(_ f: Face, camera: Frame, moving: Bool) {
    face = f
    self.moving = moving
    let v = f.vertices.map(camera.vector)
    vertices = v
    points = v.map(\.xy2)
    let low = v.reduce(v[0], simd_min)
    let high = v.reduce(v[0], simd_max)
    bounds = CGRect(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y)
    normal = camera.vector(f.plane.z)
    depth = v.reduce(0) { $0 + $1.z } / Double(v.count)
  }
  func z(_ p: V) -> Double {
    vertices[0].z - (p - points[0]).dot(normal.xy2) / normal.z
  }
  func overlap(_ b: Panel) -> V? {
    guard bounds.intersects(b.bounds), abs(normal.z) > 1e-7, abs(b.normal.z) > 1e-7 else {
      return nil
    }
    var poly = points
    let sign: Double = (b.normal.z < 0) != b.face.back ? -1 : 1
    for e in b.points.edges {
      let n = (e.b - e.a).normal * sign
      var result = [V]()
      for line in poly.edges {
        let d = (line.a - e.a).dot(n)
        let t = (line.b - e.a).dot(n)
        if d >= 0 { result.append(line.a) }
        if d * t < 0 { result.append(line.a + (line.b - line.a) * (d / (d - t))) }
      }
      guard result.count >= 3 else { return nil }
      poly = result
    }
    return poly.area > 1e-7 ? poly.reduce(.zero, +) * (1 / Double(poly.count)) : nil
  }
  static func sorted(_ panels: [Panel]) -> [Panel] {
    let ids = panels.indices
    let byDepth = ids.sorted { panels[$0].depth < panels[$1].depth }
    if panels.count > 160 { return byDepth.map { panels[$0] } }
    var above = Array(repeating: [Int](), count: panels.count)
    var counts = Array(repeating: 0, count: panels.count)
    for i in ids {
      let a = panels[i]
      for j in ids where j > i {
        let b = panels[j]
        guard let sample = a.overlap(b) else { continue }
        let gap = a.z(sample) - b.z(sample)
        let forward = abs(gap) < 1e-6 ? a.normal.z > 0 : gap < 0
        above[forward ? i : j].append(forward ? j : i)
        counts[forward ? j : i] += 1
      }
    }
    var result = [Panel]()
    while let i = byDepth.first(where: { counts[$0] == 0 })
      ?? byDepth.first(where: { counts[$0] > 0 })
    {
      counts[i] = -1
      result.append(panels[i])
      for j in above[i] where counts[j] > 0 { counts[j] -= 1 }
    }
    return result
  }
}
