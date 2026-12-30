import Foundation

/// A mark belongs to one side of the original sheet. No screen positions
/// are saved, and unfolding never replaces or duplicates the strokes.
public struct InkStroke: Codable {
  public let back: Bool
  public private(set) var points: [V]
  public init(at point: V, back: Bool) {
    self.back = back
    points = [point]
  }
  public mutating func append(_ point: V) {
    guard let previous = points.last, (point - previous).length > 0.08 else { return }
    points.append(point)
  }
}

extension Face {
  public func paperCoordinate(at local: V) -> V {
    transfer(Segment(local, local), toMaterial: true).a
  }
  public func localCoordinate(at paper: V) -> V {
    transfer(Segment(paper, paper), toMaterial: false).a
  }
}
