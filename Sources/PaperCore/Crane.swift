import Foundation
import simd

/// A traditional square / bird base. The four quadrants have the same
/// five material triangles. Moving the vertices below never cuts the sheet.
public enum Crane {
  public static let steps = [
    "Fold corner to corner", "Collapse the square base", "Lift the front petal",
    "Lift the back petal", "Reverse the neck", "Reverse the tail",
    "Turn down the beak", "Spread the wings",
  ]
  static let r = 140.0
  static let h = 1 - sqrt(0.5)
  static let origin = P.zero
  static let root = P(0, -h * r, 0)

  // Bisect each corner during the square-base collapse. The midpoint
  // is the intersection of spheres about the center and its two corners.
  static func base(side: Double, front: Double, progress: Double) -> (P, P, P) {
    if progress < 1 {
      let a = front > 0 ? 0 : .pi * (1 - progress)
      let tip = P(0, -cos(a), -sin(a)) * r
      let edge = P(side * r, 0, 0)
      return (tip, edge, (tip + edge) * 0.5)
    }
    if progress >= 2 { return (P(0, -r, 0), P(0, -r, 0), P(side * r / 2, -r / 2, 0)) }
    let t = (progress - 1) * Double.pi / 2
    let opening = 0.55 * sqrt(sin(2 * t))
    let a = P(0, -cos(opening), front * sin(opening))
    let b = P(side * cos(t), -sin(t), 0)
    let dot = simd_dot(a, b)
    let foot = (a + b) * (0.5 / (1 + dot))
    let n = simd_normalize(simd_cross(a, b))
    let m = foot + n * (side * front * sqrt(max(0, 0.5 - simd_length_squared(foot))))
    return (a * r, b * r, m * r)
  }

  static func hinge(_ part: Face, through axis: Axis, amount: Double) -> [Face] {
    guard amount > 0 else { return [part] }
    var pieces = [Face]()
    if let rest = part.clipped(axis.reversed) { pieces.append(rest) }
    if var lift = part.clipped(axis) {
      if amount >= 1 {
        lift = lift.turned(over: axis)
      } else {
        lift.pose = Frame().turned(
          axis: (axis.normal.normal * -1).xyz, through: axis.point.xyz, radians: amount * .pi)
      }
      pieces.append(lift)
    }
    return pieces
  }

  static func leg(_ face: Face, side: Double, progress: Double) -> [Face] {
    let amount = max(0, min(1, progress - (side < 0 ? 4 : 5)))
    guard amount > 0 else { return [face] }
    let a = root.xy2
    let axis = Axis(a, a + V(-1, side * (side < 0 ? 0.38 : 0.69)))
    let parts = hinge(face.expressed(in: Frame()), through: axis, amount: amount)
    guard side < 0 && progress > 6 else { return parts }
    let neck = axis.reflected(V(0, -r))
    let bend = a + (neck - a) * 0.70
    let head = Axis(bend, bend + V(1, -0.15))
    return parts.flatMap { hinge($0, through: head, amount: min(1, progress - 6)) }
  }

  public static func faces(at progress: Double) -> [Face] {
    if progress <= 0 { return [.square] }
    var inner = [Face]()
    var outer = [Face]()
    for front in [-1.0, 1.0] {
      for side in [-1.0, 1.0] {
        let s = V(0, -front * r)
        let e = V(side * r, 0)
        let m = (s + e) * 0.5
        let c = m * (2 * h)
        let b = s * h
        var (S, E, M) = base(side: side, front: front, progress: progress)
        let C = M * (2 * h)
        let H = S * h
        if progress > 2 {
          // The petal tip rotates about the base. Its free edge midpoint
          // must stay equidistant from the tip and the stationary leg.
          let t = max(0, min(1, progress - (front > 0 ? 2 : 3))) * Double.pi
          let length = 1 - h
          let k = (length / h) * cos(t / 2)
          let d = 2 * h * k / (1 + k * k)
          S = H + P(0, -cos(t), front * sin(t)) * (length * r)
          M = H + P(side * k, -cos(t / 2), front * sin(t / 2)) * (d * r)
        }
        let body = Face.triangle(.zero, c, b, origin, C, H)
        let wingA = Face.triangle(b, c, s, H, C, S)
        let wingB = Face.triangle(s, c, m, S, C, M)
        let thigh = Face.triangle(.zero, c, e, origin, C, E)
        let shin = Face.triangle(c, m, e, C, M, E)
        inner += leg(thigh, side: side, progress: progress)
        inner += leg(shin, side: side, progress: progress)
        outer.append(body)
        for var wing in [wingA, wingB] {
          let open = max(0, min(1, progress - 7))
          if open > 0 {
            wing.pose = wing.plane.turned(
              axis: P(1, 0, 0), through: root, radians: front * 1.29 * open)
          }
          outer.append(wing)
        }
      }
    }
    return inner + outer
  }
}

extension Crane {
  /// Collect only actual hinges, excluding the triangulation inside a panel.
  public static func marks(through count: Int) -> [Segment] {
    guard count > 0 else { return [] }
    var marks = [Segment]()
    for step in 0..<count {
      let parts = faces(at: Double(step) + 0.5)
      for (i, f) in parts.enumerated() {
        for edge in f.material.edges {
          if marks.contains(where: {
            ($0.midpoint - edge.midpoint).length < 1e-6
              && ($0.closest(to: edge.a) - edge.a).length < 1e-6
          }) {
            continue
          }
          if parts.dropFirst(i + 1).contains(where: { g in
            simd_dot(f.plane.z, g.plane.z) < 0.999999
              && g.material.edges.contains(where: edge.sharesEdge)
          }) {
            marks.append(edge)
          }
        }
      }
    }
    return marks
  }

  public static func score(_ faces: [Face], with marks: [Segment]) -> [Face] {
    faces.map { f in
      var marked = f
      marked.scores = marks.compactMap { edge in
        guard f.material.encloses(edge.a) && f.material.encloses(edge.b) else { return nil }
        return f.transfer(edge, toMaterial: false)
      }
      return marked
    }
  }
}
