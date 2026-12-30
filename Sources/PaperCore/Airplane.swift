import Foundation

/// Each lesson describes a target in the original A4 coordinates. It never
/// generates a model or advances a fold. The user supplies the stroke and hinge travel.
public enum AirplaneStep: Int, Codable, CaseIterable {
  case orbit, reset, center, open, leftCorner, rightCorner, leftNose, rightNose
  case leftWing, rightWing, spine, inspect, complete

  public var next: Self { Self(rawValue: rawValue + 1) ?? .complete }
  public var wing: Bool { self == .leftWing || self == .rightWing }
  public var line: Segment? {
    let nose = V(0, 148.5)
    let side: Double = [.leftCorner, .leftNose, .leftWing].contains(self) ? -1 : 1
    let slope = 1 + sqrt(2.0)  // The second pair of creases bisects 45 degrees.
    switch self {
    case .center, .spine: return Segment(nose, V(0, -148.5))
    case .leftCorner, .rightCorner: return Segment(nose, V(side * 105, 43.5))
    case .leftNose, .rightNose: return Segment(nose, V(side * 105, 148.5 - 105 * slope))
    case .leftWing, .rightWing:
      return Segment(nose, V(side * 30, -148.5))
    default: return nil
    }
  }

  public func matches(_ a: V, _ b: V) -> Bool {
    guard let line else { return false }
    return ((a - line.a).length < 1e-5 && (b - line.b).length < 1e-5)
      || ((b - line.a).length < 1e-5 && (a - line.b).length < 1e-5)
  }

  public func correctSide(_ axis: Axis) -> Bool {
    switch self {
    case .leftCorner, .leftNose, .leftWing: return axis.distance(V(-105, 148.5)) > 0
    case .rightCorner, .rightNose, .rightWing: return axis.distance(V(105, 148.5)) > 0
    default: return true
    }
  }
  public func accepts(travel: Double) -> Bool {
    line != nil && (wing ? (78.0...102.0).contains(travel * 180) : travel >= 1)
  }
}
