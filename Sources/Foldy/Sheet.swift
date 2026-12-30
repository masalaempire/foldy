import AppKit
import PaperCore
import simd

extension V {
  init(_ p: CGPoint) { self.init(p.x, p.y) }
  var cg: CGPoint { CGPoint(x: x, y: y) }
}

struct Sheet: Codable {
  var faces = [Face.a4]
  var unfolds = [[Face]]()
  var center: V
  var rotation = -0.044
  var scale: Double
  // Optional for desks saved by the original flat version.
  var view: Frame?
  var lesson: AirplaneStep?
  var solo: Bool?
  var isolated: Bool { solo == true || lesson != nil || craneStep != nil }
  // Saved cranes can still be viewed and unfolded.
  var craneStep: Int?
  var craneFurthest: Int?
  var strokes: [InkStroke]?
  var lastAngle: Double?
  var camera: Frame { (view ?? Frame()).turned(axis: P(0, 0, 1), radians: rotation) }
  var pivot: P {
    let v = faces.flatMap(\.vertices)
    guard let a = v.first else { return .zero }
    return (v.reduce(a, simd_min) + v.reduce(a, simd_max)) * 0.5
  }
  var points: [V] {
    let cam = camera
    return faces.flatMap(\.vertices).map { cam.vector($0).xy2 }
  }
  var focus: V { points.centerOfBounds }
  init(in bounds: CGRect) {
    center = V(bounds.midX, bounds.midY + 20)
    scale = Self.fit(bounds)
  }
  static func fit(_ rect: CGRect) -> Double {
    min((rect.height - 158) / 297, (rect.width - 210) / 210)
  }
  func screen(_ p: P) -> V { center + camera.vector(p).xy2 * scale }
  func project(_ p: V, on plane: Frame) -> V { screen(plane.point(p)) }

  // Invert the two projected basis vectors to cast a ray onto a particular panel.
  func local(_ p: V, on plane: Frame) -> V? {
    let cam = camera
    let a = cam.vector(plane.x).xy2
    let b = cam.vector(plane.y).xy2
    let d = (p - screen(plane.o)) * (1 / scale)
    let det = a.normal.dot(b)
    guard abs(det) > 0.00001 else { return nil }
    return V(d.normal.dot(b) / det, a.normal.dot(d) / det)
  }
  func pick(_ p: V) -> Frame? { surface(p)?.face.plane }
  func surface(_ p: V) -> (face: Face, local: V, back: Bool)? {
    var best = -Double.infinity
    var hit: (face: Face, local: V, back: Bool)?
    let cam = camera
    for f in faces {
      let plane = f.plane
      guard let q = local(p, on: plane), f.points.encloses(q) else { continue }
      let depth = cam.vector(plane.point(q)).z
      if depth > best + 1e-7 || (abs(depth - best) < 1e-7 && cam.vector(plane.z).z > 0) {
        best = depth
        hit = (f, q, f.back != (cam.vector(plane.z).z < 0))
      }
    }
    return hit
  }
  func contains(_ p: V) -> Bool {
    if pick(p) != nil { return true }
    // A sheet edge-on still has a grab target for orbiting back.
    return faces.contains { f in
      f.vertices.map(screen).edges.contains { ($0.closest(to: p) - p).length < 4 }
    }
  }
  mutating func orbit(_ delta: V) {
    guard delta.length > 0 else { return }
    let origin = pivot
    let old = screen(origin)
    let axis = delta.normal.rotated(-rotation).xyz
    view = (view ?? Frame()).turned(axis: axis, radians: delta.length * 0.009)
    center = center + (old - screen(origin))
  }
  mutating func orient(turn: Double = 0, factor: Double = 1, in bounds: CGRect) {
    let origin = pivot
    let old = screen(origin)
    rotation += turn
    scale = max(0.25, min(14, scale * factor))
    center = center + (old - screen(origin))
    constrain(bounds)
  }
  mutating func constrain(_ bounds: CGRect) {
    let pivot = center + focus * scale
    center =
      center
      + V(
        max(55, min(bounds.width - 108, pivot.x)),
        max(85, min(bounds.height - 50, pivot.y))) - pivot
  }
  mutating func flip() {
    orbit(V(Double.pi / 0.009, 0))
  }
  func onPlane(_ basis: Frame) -> [Face] {
    faces.filter { basis.parallelPlane($0.plane) }.map { $0.expressed(in: basis) }
  }
  func snap(_ point: V, on basis: Frame, from start: V? = nil, exact: Bool = false) -> V {
    if exact { return point }
    let coplanar = onPlane(basis)
    let focus = coplanar.flatMap(\.points).centerOfBounds
    let edges = coplanar.flatMap { $0.points.edges + $0.scores }
    let radius = 10 / scale
    let targets = [focus] + edges.flatMap { [$0.a, $0.b, $0.midpoint] }
    if let target = targets.min(by: { ($0 - point).length < ($1 - point).length }),
      (target - point).length <= radius
    {
      return target
    }
    var p = point
    if let edge = edges.map({ $0.closest(to: point) }).min(by: {
      ($0 - point).length < ($1 - point).length
    }),
      (edge - point).length < radius
    {
      p = edge
    }
    if let a = start {
      let d = p - a
      let angle = atan2(d.y, d.x)
      let snapped = (angle / (.pi / 4)).rounded() * (.pi / 4)
      if abs(angle - snapped) < 0.055 { p = a + V(cos(snapped), sin(snapped)) * d.length }
    }
    return p
  }
}

struct Desk: Codable {
  var sheets: [Sheet]
  var active: Int
  init(_ bounds: CGRect) {
    sheets = [Sheet(in: bounds)]
    active = 0
  }
  var current: Sheet {
    get { sheets[active] }
    set { sheets[active] = newValue }
  }
  mutating func select(_ index: Int) {
    sheets.append(sheets.remove(at: index))
    active = sheets.count - 1
  }
  static var url: URL {
    URL.applicationSupportDirectory.appending(path: "Foldy/Desk.json")
  }
  static func restore(_ bounds: CGRect) -> Desk {
    guard let data = try? Data(contentsOf: url),
      var desk = try? JSONDecoder().decode(Desk.self, from: data),
      desk.sheets.indices.contains(desk.active)
    else { return Desk(bounds) }
    for i in desk.sheets.indices { desk.sheets[i].constrain(bounds) }
    return desk
  }
  func save() throws {
    try FileManager.default.createDirectory(
      at: Self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONEncoder().encode(self).write(to: Self.url, options: .atomic)
  }
}

struct PaperHit {
  let sheet: Int
  let plane: Frame
  let uv: V
  let world: P
  let back: Bool
}
struct WritingSession {
  var lastTip: V?
  var last: PaperHit?
  var recorded = false
}
extension Desk {
  func mark(at p: V) -> PaperHit? {
    for i in sheets.indices.reversed() {
      if i != active && (current.isolated || sheets[i].isolated) { continue }
      guard let hit = sheets[i].surface(p) else { continue }
      let uv = hit.face.paperCoordinate(at: hit.local)
      return PaperHit(
        sheet: i, plane: hit.face.plane, uv: uv, world: hit.face.plane.point(hit.local),
        back: hit.back)
    }
    return nil
  }
}
