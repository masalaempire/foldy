import Foundation

public struct V: Codable, Equatable {
  public var x: Double
  public var y: Double
  public init(_ x: Double, _ y: Double) {
    self.x = x
    self.y = y
  }
  public static let zero = V(0, 0)
  public static func + (l: V, r: V) -> V { V(l.x + r.x, l.y + r.y) }
  public static func - (l: V, r: V) -> V { V(l.x - r.x, l.y - r.y) }
  public static func * (l: V, r: Double) -> V { V(l.x * r, l.y * r) }
  public func dot(_ other: V) -> Double { x * other.x + y * other.y }
  public var normal: V { V(-y, x) }
  public var length: Double { hypot(x, y) }
  public var unit: V { self * (1 / max(length, 1e-12)) }
  public func rotated(_ r: Double) -> V { self * cos(r) + normal * sin(r) }
}

public struct Axis: Codable {
  public let point: V
  public let normal: V
  public init(_ a: V, _ b: V) {
    point = a
    normal = (b - a).unit.normal
  }
  private init(point: V, normal: V) {
    self.point = point
    self.normal = normal
  }
  public var reversed: Axis { Axis(point: point, normal: normal * -1) }
  public func distance(_ p: V) -> Double { (p - point).dot(normal) }
  public func reflected(_ p: V) -> V { p - normal * (2 * distance(p)) }

  /// Orthographic rotation around an in-plane line. Height drives light and perspective.
  public func lift(_ p: V, radians: Double) -> (point: V, height: Double) {
    let d = distance(p)
    return (p + normal * (d * (cos(radians) - 1)), d * sin(radians))
  }
}

public struct Segment: Codable {
  public let a, b: V
  public init(_ a: V, _ b: V) {
    self.a = a
    self.b = b
  }
  public var midpoint: V { (a + b) * 0.5 }
  public func closest(to p: V) -> V {
    let u = (b - a).unit
    return a + u * max(0, min((b - a).length, (p - a).dot(u)))
  }

  // Sharing a point alone doesn't join two flaps across the fold line.
  func sharesEdge(_ other: Segment) -> Bool {
    let u = (b - a).unit
    let v = other.a - a
    let w = other.b - a
    guard abs(v.dot(u.normal)) < 1e-6, abs(w.dot(u.normal)) < 1e-6 else { return false }
    return min((b - a).length, max(v.dot(u), w.dot(u))) > max(0, min(v.dot(u), w.dot(u))) + 1e-6
  }
}

extension Array where Element == V {
  public var edges: [Segment] { indices.map { Segment(self[$0], self[($0 + 1) % count]) } }
  public var area: Double { abs(edges.reduce(0) { $0 + $1.a.normal.dot($1.b) }) / 2 }
  public var centerOfBounds: V {
    guard let p = first else { return .zero }
    var x = p.x
    var y = p.y
    var X = x
    var Y = y
    for v in self {
      x = Swift.min(x, v.x)
      X = Swift.max(X, v.x)
      y = Swift.min(y, v.y)
      Y = Swift.max(Y, v.y)
    }
    return V((x + X) / 2, (y + Y) / 2)
  }
  public func encloses(_ p: V) -> Bool {
    var positive = false
    var negative = false
    for edge in edges {
      let d = (edge.b - edge.a).normal.dot(p - edge.a)
      if d > 1e-7 { positive = true }
      if d < -1e-7 { negative = true }
      if positive && negative { return false }
    }
    return count >= 3 && (positive || negative)
  }
}

/// Convex piece of an uncut sheet, with corresponding coordinates on the original A4.
/// Original coordinates let us distinguish touching layers from connected material.
public struct Face: Codable {
  public var points: [V]
  public var material: [V]
  public var back = false
  public var scores: [Segment] = []
  public var pose: Frame?

  public static let a4: Face = {
    let corners = [V(-105, -148.5), V(105, -148.5), V(105, 148.5), V(-105, 148.5)]
    return Face(points: corners, material: corners)
  }()

  public func turned(over line: Axis) -> Face {
    Face(
      points: points.map(line.reflected), material: material, back: !back,
      scores: scores.map { Segment(line.reflected($0.a), line.reflected($0.b)) })
  }

  // Sutherland–Hodgman clipping against the positive half-plane, in millimeters.
  func clipped(_ line: Axis) -> Face? {
    var p: [V] = []
    var uv: [V] = []
    let ds = points.map { abs(line.distance($0)) < 1e-7 ? 0 : line.distance($0) }
    if !ds.contains(where: { $0 > 0 }) { return nil }
    if !ds.contains(where: { $0 < 0 }) { return self }
    for i in points.indices {
      let j = (i + 1) % points.count
      if ds[i] >= 0 {
        p.append(points[i])
        uv.append(material[i])
      }
      if ds[i] * ds[j] < 0 {
        let t = ds[i] / (ds[i] - ds[j])
        p.append(points[i] + (points[j] - points[i]) * t)
        uv.append(material[i] + (material[j] - material[i]) * t)
      }
    }
    guard p.area > 1e-9 else { return nil }
    let marks = scores.compactMap { edge -> Segment? in
      let a = line.distance(edge.a)
      let b = line.distance(edge.b)
      if a >= 0 && b >= 0 { return edge }
      if a <= 0 && b <= 0 { return nil }
      let mid = edge.a + (edge.b - edge.a) * (a / (a - b))
      return a > 0 ? Segment(edge.a, mid) : Segment(mid, edge.b)
    }
    return Face(points: p, material: uv, back: back, scores: marks, pose: pose)
  }

  public func crossing(_ line: Axis) -> Segment? {
    var hits: [V] = []
    for edge in points.edges {
      let a = line.distance(edge.a)
      let b = line.distance(edge.b)
      if abs(a) < 1e-7 { hits.append(edge.a) }
      if a * b < 0 { hits.append(edge.a + (edge.b - edge.a) * (a / (a - b))) }
    }
    let sorted = hits.sorted { $0.dot(line.normal.normal) < $1.dot(line.normal.normal) }
    guard let a = sorted.first, let b = sorted.last, (a - b).length > 1e-5 else { return nil }
    return Segment(a, b)
  }

  func touchesMaterial(_ other: Face) -> Bool {
    let edges = other.material.edges
    return material.edges.contains { e in edges.contains(where: e.sharesEdge) }
  }

}

public struct Fold {
  public let axis: Axis
  public let fixed, flap: [Face]
  public let scored: [Face]
  public var finished: [Face] { fixed + flap.reversed().map { $0.turned(over: axis) } }

  public init?(_ faces: [Face], around axis: Axis, topAt seed: V? = nil) {
    let upper = faces.map { $0.clipped(axis) }
    let lower = faces.map { $0.clipped(axis.reversed) }
    var selected = Set(upper.indices.filter { upper[$0] != nil })
    if let seed {
      guard
        let start = upper.indices.last(where: { upper[$0]?.points.encloses(seed) == true })
          ?? selected.max()
      else { return nil }
      // Only material shared on the moving side joins two pieces. Stacked
      // layers may touch in the view without belonging to the selected tip.
      var queue = [start]
      selected = [start]
      while let i = queue.popLast() {
        for j in upper.indices where !selected.contains(j) {
          guard let next = upper[j], let current = upper[i] else { continue }
          if current.touchesMaterial(next) {
            selected.insert(j)
            queue.append(j)
          }
        }
      }
    }
    var still: [Face] = []
    var moving: [Face] = []
    var marked = faces
    for i in faces.indices {
      guard selected.contains(i), let part = upper[i] else {
        still.append(faces[i])
        continue
      }
      moving.append(part)
      if let rest = lower[i] {
        still.append(rest)
        if let crease = faces[i].crossing(axis) { marked[i].scores.append(crease) }
      }
    }
    guard moving.reduce(0, { $0 + $1.points.area }) > 1,
      still.reduce(0, { $0 + $1.points.area }) > 1
    else { return nil }
    self.axis = axis
    fixed = still
    flap = moving
    scored = marked
  }
}

extension Face {
  /// Transfer a segment between the folded and original sheet using this
  /// facet's rigid transform. Reflections reverse the perpendicular axis.
  func transfer(_ edge: Segment, toMaterial: Bool) -> Segment {
    let src = toMaterial ? points : material
    let dst = toMaterial ? material : points
    let k = src.indices.max { (src[$0] - src[0]).length < (src[$1] - src[0]).length }!
    let u = (src[k] - src[0]).unit
    let v = (dst[k] - dst[0]).unit
    func map(_ p: V) -> V {
      let d = p - src[0]
      return dst[0] + v * d.dot(u) + v.normal * (d.dot(u.normal) * (back ? -1 : 1))
    }
    return Segment(map(edge.a), map(edge.b))
  }
}

extension Fold {
  /// A crease made through a stack leaves marks on each original layer.
  /// Older snapshots contain ancestors of these facets, so each new mark
  /// lies wholly on one of their material polygons.
  public func record(on previous: [Face], history: inout [[Face]]) {
    Face.record(scored: scored, previous: previous, history: &history)
  }
}
extension Face {
  static func record(scored: [Face], previous: [Face], history: inout [[Face]]) {
    if !history.isEmpty {
      for i in scored.indices where scored[i].scores.count > previous[i].scores.count {
        let cut = scored[i].transfer(scored[i].scores.last!, toMaterial: true)
        for step in history.indices {
          guard let j = history[step].firstIndex(where: { $0.material.encloses(cut.midpoint) })
          else { continue }
          let mark = history[step][j].transfer(cut, toMaterial: false)
          history[step][j].scores.append(mark)
        }
      }
    }
    history.append(scored)
  }
}
