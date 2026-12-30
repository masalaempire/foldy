import Foundation

/// Each stroke starts at the current lid angle, with a little play for sensor jitter.
/// No fold is latched until the hardware has crossed the entire travel threshold.
public struct Hinge {
  public private(set) var baseline: Double?
  public private(set) var progress = 0.0
  public private(set) var latched = false
  public init() {}
  public var target: Double? {
    guard let start = baseline, start >= 65 else { return nil }
    return max(40, start - 40)
  }
  public mutating func read(_ degrees: Double?) {
    guard !latched else { return }
    guard let degrees, degrees.isFinite, (0...180).contains(degrees) else {
      self = Hinge()
      return
    }
    baseline = max(baseline ?? degrees, degrees)
    guard let start = baseline, let end = target else { return }
    progress = max(0, min(1, (start - degrees - 2) / (start - end - 2)))
    latched = degrees <= end
  }
}

/// Analytic damped spring, stable even after a dropped frame.
public struct Spring {
  public var value = 0.0
  public var velocity = 0.0
  public init() {}
  public mutating func step(to target: Double, dt: Double, rate: Double = 28) {
    let delta = value - target
    let c = velocity + rate * delta
    let decay = exp(-rate * dt)
    value = target + (delta + c * dt) * decay
    velocity = (velocity - c * rate * dt) * decay
    if abs(target - value) < 0.0002 && abs(velocity) < 0.01 {
      value = target
      velocity = 0
    }
  }
}

/// Reversing an unfinished stroke simply lowers the flap. Only continuous
/// sensor samples at a steady angle may commit a partial bend.
public struct Stroke {
  public static let settleTime = 3.0
  public static let countdownTime = 3.0
  public private(set) var hinge = Hinge()
  public private(set) var held: Double?
  public private(set) var remaining: Double?
  private var reference: Double?
  private var since = 0.0
  private var last = 0.0
  public init() {}
  public var travel: Double { held ?? hinge.progress }
  public var ready: Bool { hinge.latched || held != nil }

  public mutating func cancelTimer() {
    reference = nil
    remaining = nil
  }

  public mutating func read(
    _ sample: Double?, at time: Double = ProcessInfo.processInfo.systemUptime,
    holdRange: ClosedRange<Double>? = 0...180
  ) {
    guard !ready else { return }
    hinge.read(sample)
    guard let sample, !hinge.latched, hinge.progress > 0,
      holdRange?.contains(hinge.progress * 180) == true
    else {
      cancelTimer()
      return
    }
    defer { last = time }
    // Allow one tick of HID jitter, but never count disconnected or stale time.
    guard let reference, abs(sample - reference) <= 1, time >= last, time - last < 0.6 else {
      self.reference = sample
      since = time
      remaining = nil
      return
    }
    let elapsed = time - since
    guard elapsed >= Self.settleTime else { return }
    let seconds = Self.settleTime + Self.countdownTime - elapsed
    if seconds > 0 {
      remaining = seconds
    } else {
      held = hinge.progress
      remaining = nil
    }
  }
}
