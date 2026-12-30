import Foundation

/// A felt pen lying on the desk. Local X runs from the writing tip to the tail.
public struct Marker {
  public enum Part { case barrel, cap }
  public enum Feedback { case opened, closed }

  public struct Body {
    public fileprivate(set) var center: V
    public fileprivate(set) var angle: Double
    public fileprivate(set) var velocity = V.zero
    public fileprivate(set) var spin = 0.0
    public var axis: V { V(cos(angle), sin(angle)) }
    public func point(_ x: Double) -> V { center + axis * x }
    public func local(_ p: V) -> V { (p - center).rotated(-angle) }
    fileprivate mutating func coast(_ dt: Double, friction: Double) {
      center = center + velocity * dt
      angle += spin * dt
      velocity = velocity * exp(-friction * dt)
      spin *= exp(-5 * dt)
      if velocity.length < 3 { velocity = .zero }
      if abs(spin) < 0.025 { spin = 0 }
    }
    fileprivate mutating func confine(_ size: V, from: Double, to: Double) {
      let a = point(from)
      let b = point(to)
      let dx = max(14 - min(a.x, b.x), 0) + min(size.x - 14 - max(a.x, b.x), 0)
      let dy = max(14 - min(a.y, b.y), 0) + min(size.y - 14 - max(a.y, b.y), 0)
      center = center + V(dx, dy)
      if dx * velocity.x < 0 {
        velocity.x *= -0.34
        spin *= -0.55
      }
      if dy * velocity.y < 0 {
        velocity.y *= -0.34
        spin *= -0.55
      }
    }
  }
  private struct Grip {
    var part: Part
    var position: V
    var offset: V
    var time: Double
    var lifted: Bool
    var pulling: Bool
  }
  public private(set) var barrel: Body
  public private(set) var cap: Body
  public private(set) var capped = true
  private var grip: Grip?
  private var pull = Spring()
  private var lean = 0.0
  private var settling = false
  public var held: Part? { grip?.part }
  public var tip: V { barrel.point(-114) }
  public var writes: Bool { !capped && held == .barrel && grip?.lifted == false }
  public var nearTip: Bool {
    guard !capped else { return false }
    return (cap.center - tip).length < 34 || (cap.point(33) - tip).length < 21
  }
  public var moving: Bool {
    barrel.velocity.length > 0 || cap.velocity.length > 0 || barrel.spin != 0 || cap.spin != 0
      || pull.value != 0 || abs(lean) > 0.01 || settling
  }

  public init(size: V) {
    let p = V(size.x - 126, max(315, size.y * 0.52))
    barrel = Body(center: p, angle: 1.17)
    cap = barrel
    resize(size)
  }

  private mutating func seat() {
    cap = Body(
      center: barrel.point(-107 - pull.value) + barrel.axis.normal * lean,
      angle: barrel.angle - lean * 0.022)
  }
  public mutating func resize(_ size: V) {
    if !capped && held == .barrel {
      // The user's hand can raise the tail past the desktop edge while
      // writing. Keep the nib and a graspable section of the neck in view.
      barrel.confine(size, from: -106, to: -84)
    } else if !settling {
      barrel.confine(size, from: capped ? -129 : -105, to: 99)
    }
    if capped { seat() } else { cap.confine(size, from: -23, to: 23) }
  }
  public func hit(_ p: V) -> Part? {
    let c = cap.local(p)
    if abs(c.x) <= 39 && abs(c.y) <= 20 { return .cap }
    let b = barrel.local(p)
    if b.x >= -119 && b.x <= 115 && abs(b.y) <= (b.x < -84 ? 12 : 17) { return .barrel }
    return nil
  }

  public mutating func grab(_ part: Part, at p: V, time: Double, lifted: Bool) {
    let body = part == .barrel ? barrel : cap
    grip = Grip(
      part: part, position: p, offset: body.local(p), time: time, lifted: lifted,
      pulling: capped && part == .cap)
    if part == .barrel || capped {
      settling = false
      barrel.velocity = .zero
      barrel.spin = 0
    }
    if part == .cap {
      cap.velocity = .zero
      cap.spin = 0
    }
  }
  public mutating func lift(_ lifted: Bool) { grip?.lifted = lifted }

  /// The seated cap slides axially with a little play. Once the lip clears
  /// the collar, the cap and barrel receive opposite impulses.
  @discardableResult public mutating func move(to p: V, time: Double, size: V) -> Feedback? {
    guard var hand = grip else { return nil }
    let dt = min(0.1, max(1.0 / 240, time - hand.time))
    let delta = p - hand.position
    let speed = min(1100, delta.length / dt)
    hand.position = p
    hand.time = time
    if hand.pulling {
      let rest = barrel.point(-107) + hand.offset.rotated(barrel.angle)
      let d = p - rest
      let axial = -d.dot(barrel.axis)
      let side = d.dot(barrel.axis.normal)
      pull.value = max(0, min(47, axial * 0.79 + abs(side) * 0.2))
      lean = min(5, max(-5, side * 0.19))
      seat()
      if axial >= 48 || abs(side) > 46 || d.length > 66 {
        capped = false
        hand.pulling = false
        cap.center = barrel.point(-176) + barrel.axis.normal * lean
        cap.velocity = barrel.axis * -180 + delta.unit * (speed * 0.3)
        cap.spin = min(6, max(-6, side * 0.10))
        barrel.velocity = barrel.axis * 48
        barrel.spin = -cap.spin * 0.055
        hand.offset = cap.local(p).unit * min(32, cap.local(p).length)
        pull = Spring()
        lean = 0
        grip = hand
        return .opened
      }
      grip = hand
      return nil
    }
    var body = hand.part == .barrel ? barrel : cap
    let arm = hand.offset.rotated(body.angle)
    let writing = hand.part == .barrel && !hand.lifted && !capped
    // Resist rotation at the writing grip. A freely carried piece pivots
    // around the pickup point, with more leverage near either end.
    if !writing {
      let inertia: Double = hand.part == .cap ? 700 : 6400
      let turn = arm.normal.dot(delta) / (inertia + arm.dot(arm))
      body.angle += max(-0.24, min(0.24, turn))
      body.spin = body.spin * 0.62 + min(7, max(-7, turn / dt)) * 0.38
    } else {
      body.spin = 0
    }
    body.center = p - hand.offset.rotated(body.angle)
    body.velocity = body.velocity * 0.52 + delta.unit * (speed * 0.48)
    if hand.part == .barrel { barrel = body } else { cap = body }
    grip = hand
    resize(size)
    return nil
  }

  @discardableResult public mutating func release(time: Double, size: V) -> Feedback? {
    guard let hand = grip else { return nil }
    let writing = writes
    grip = nil
    if hand.pulling { return nil }
    if nearTip && !writing {
      capped = true
      settling = false
      barrel.velocity = .zero
      barrel.spin = 0
      pull = Spring()
      lean = 0
      resize(size)
      return .closed
    }
    let toss = time - hand.time < 0.075
    if hand.part == .barrel {
      settling = !capped
      if !toss || writing {
        barrel.velocity = .zero
        barrel.spin = 0
      } else {
        barrel.velocity = barrel.velocity * 0.42
      }
    } else if !toss {
      cap.velocity = .zero
      cap.spin = 0
    } else {
      cap.velocity = cap.velocity * 0.68
    }
    return nil
  }

  public mutating func stop(size: V) {
    settling = false
    grip = nil
    barrel.velocity = .zero
    barrel.spin = 0
    cap.velocity = .zero
    cap.spin = 0
    pull = Spring()
    lean = 0
    resize(size)
  }

  public mutating func step(dt: Double, size: V) {
    guard dt > 0 else { return }
    let iterations = max(1, Int(ceil(dt * 120)))
    let h = dt / Double(iterations)
    for _ in 0..<iterations {
      if held != .barrel && !(capped && held == .cap) { barrel.coast(h, friction: 7.5) }
      if settling {
        var contained = barrel
        contained.confine(size, from: -105, to: 99)
        let adjustment = contained.center - barrel.center
        if adjustment.length < 0.25 {
          barrel = contained
          settling = false
        } else {
          barrel.center = barrel.center + adjustment * (1 - exp(-20 * h))
        }
      }
      if capped {
        if held != .cap {
          pull.step(to: 0, dt: h, rate: 39)
          lean *= exp(-37 * h)
        }
      } else {
        if held != .cap { cap.coast(h, friction: 5.6) }
        if held == nil { collide() }
      }
      resize(size)
    }
  }

  private mutating func collide() {
    let a = Segment(barrel.point(-100), barrel.point(98))
    let b = Segment(cap.point(-22), cap.point(22))
    let pairs = [
      (a.closest(to: b.a), b.a), (a.closest(to: b.b), b.b),
      (a.a, b.closest(to: a.a)), (a.b, b.closest(to: a.b)),
    ]
    guard let (p, q) = pairs.min(by: { ($0.0 - $0.1).length < ($1.0 - $1.1).length }) else {
      return
    }
    let d = q - p
    guard d.length < 27 else { return }
    let n = d.length > 0.001 ? d.unit : barrel.axis.normal
    let push = n * (27 - d.length)
    barrel.center = barrel.center - push * 0.19
    cap.center = cap.center + push * 0.81
    let approach = (barrel.velocity - cap.velocity).dot(n)
    if approach > 0 {
      let impulse = n * (approach * 1.3)
      cap.velocity = cap.velocity + impulse * 0.81
      barrel.velocity = barrel.velocity - impulse * 0.19
      cap.spin += (q - cap.center).normal.dot(impulse) / 1100
    }
  }
}
