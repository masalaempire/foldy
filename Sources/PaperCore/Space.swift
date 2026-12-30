import Foundation
import simd

public typealias P = SIMD3<Double>

extension V {
  public var xyz: P { P(x, y, 0) }
}
extension SIMD3 where Scalar == Double {
  public var xy2: V { V(x, y) }
}

/// An orthonormal, right-handed frame. Its XY plane is a drawing surface.
public struct Frame: Codable {
  public var o = P.zero
  public var x = P(1, 0, 0)
  public var y = P(0, 1, 0)
  public var z: P { simd_cross(x, y) }
  public init() {}
  public init(o: P, x: P, y: P) {
    self.o = o
    self.x = simd_normalize(x)
    self.y = simd_normalize(y - self.x * simd_dot(y, self.x))
  }
  public func vector(_ v: P) -> P { x * v.x + y * v.y + z * v.z }
  public func point(_ v: V) -> P { o + x * v.x + y * v.y }
  public func local(_ v: P) -> V { V(simd_dot(v - o, x), simd_dot(v - o, y)) }
  public func turned(axis: P, through pivot: P = .zero, radians: Double) -> Frame {
    let rot = simd_quatd(angle: radians, axis: simd_normalize(axis))
    return Frame(o: pivot + rot.act(o - pivot), x: rot.act(x), y: rot.act(y))
  }
  public func parallelPlane(_ b: Frame) -> Bool {
    abs(simd_dot(z, b.z)) > 1 - 1e-9 && abs(simd_dot(z, b.o - o)) < 1e-6
  }
}

extension Face {
  public static let square: Face = {
    let p = [V(0, -140), V(140, 0), V(0, 140), V(-140, 0)]
    return Face(points: p, material: p)
  }()
  public var plane: Frame { pose ?? Frame() }
  public var vertices: [P] { points.map(plane.point) }

  public func expressed(in basis: Frame) -> Face {
    let src = plane
    func map(_ p: V) -> V { basis.local(src.point(p)) }
    return Face(
      points: points.map(map), material: material, back: back != (simd_dot(basis.z, src.z) < 0),
      scores: scores.map { Segment(map($0.a), map($0.b)) }, pose: basis)
  }

  /// An isometric triangle from material coordinates and its three spatial corners.
  static func triangle(_ a: V, _ b: V, _ c: V, _ A: P, _ B: P, _ C: P) -> Face {
    let e = (b - a).unit
    let u = simd_normalize(B - A)
    let d = C - A
    let side = (c - a).dot(e.normal) > 0 ? 1.0 : -1.0
    let v = simd_normalize(d - u * simd_dot(d, u)) * side
    let x = u * e.x - v * e.y
    let y = u * e.y + v * e.x
    let frame = Frame(o: A - x * a.x - y * a.y, x: x, y: y)
    let points = side < 0 ? [a, c, b] : [a, b, c]
    return Face(points: points, material: points, pose: frame)
  }
}

/// Split only coplanar facets. Non-planar neighbors must move as rigid
/// components, or the requested fold would tear an already raised flap.
public struct Bend {
  public let basis: Frame
  public let axis: Axis
  public let fixed, flap, scored: [Face]
  public let guide: [Segment]
  public let reverse: Bool
  public let underneath: Bool
  public let farSide: Bool
  public init?(
    _ faces: [Face], in basis: Frame, around axis: Axis, topAt seed: V? = nil,
    reverse: Bool = false, underneath: Bool = false, farSide: Bool = false
  ) {
    let aligned = faces.indices.filter { basis.parallelPlane(faces[$0].plane) }
    let order = (reverse != farSide) ? Array(aligned.reversed()) : aligned
    let flat = order.map { faces[$0].expressed(in: basis) }
    guard let plan = Fold(flat, around: axis, topAt: seed) else { return nil }
    var marks = faces
    for (j, i) in order.enumerated() {
      if plan.scored[j].scores.count > flat[j].scores.count, let edge = plan.scored[j].scores.last {
        let src = faces[i].plane
        marks[i].scores.append(
          Segment(src.local(basis.point(edge.a)), src.local(basis.point(edge.b))))
      }
    }
    var still = plan.fixed
    var moving = plan.flap
    let other = faces.filter { !basis.parallelPlane($0.plane) }
    var left = Set(other.indices)
    while let i = left.first {
      left.remove(i)
      var queue = [i]
      var component = [Face]()
      while let j = queue.popLast() {
        let f = other[j]
        component.append(f)
        for k in left where f.touchesMaterial(other[k]) {
          left.remove(k)
          queue.append(k)
        }
      }
      let attached = component.contains { f in moving.contains(where: f.touchesMaterial) }
      if attached && component.contains(where: { f in still.contains(where: f.touchesMaterial) }) {
        return nil
      }
      if attached { moving += component } else { still += component }
    }
    self.axis = axis
    self.basis = basis
    self.reverse = reverse
    self.underneath = underneath
    self.farSide = farSide
    if reverse != farSide {
      still.reverse()
      moving.reverse()
    }
    fixed = still
    flap = moving
    scored = marks
    // Collapse overlapping intervals into one clean guide per connected span.
    let along = axis.normal.normal
    let spans = plan.flap.compactMap { $0.crossing(axis) }.sorted {
      $0.a.dot(along) < $1.a.dot(along)
    }
    var merged = [Segment]()
    for span in spans {
      if let last = merged.last, (span.a - last.b).dot(along) < 1e-6 {
        if (span.b - last.b).dot(along) > 0 { merged[merged.count - 1] = Segment(last.a, span.b) }
      } else {
        merged.append(span)
      }
    }
    guide = merged
  }
  public func raised(_ radians: Double) -> [Face] {
    let pivot = basis.point(axis.point)
    let direction = basis.vector((axis.normal.normal * -1).xyz)
    return flap.map { f in
      var moved = f
      moved.pose = f.plane.turned(
        axis: direction, through: pivot, radians: (reverse != underneath) ? -radians : radians)
      return moved
    }
  }
  public func finish(_ radians: Double) -> [Face] {
    let lifted = Array(raised(radians).reversed())
    var result = reverse != underneath ? lifted + fixed : fixed + lifted
    if abs(radians - .pi) < 1e-7 {
      result = result.map { basis.parallelPlane($0.plane) ? $0.expressed(in: basis) : $0 }
    }
    return result
  }
  public func record(on faces: [Face], history: inout [[Face]]) {
    Face.record(scored: scored, previous: faces, history: &history)
  }
}
