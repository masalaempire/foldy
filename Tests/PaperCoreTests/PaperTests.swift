import XCTest

@testable import PaperCore

final class PaperTests: XCTestCase {
  let middle = Axis(V(0, -100), V(0, 100))
  func testHinge() {
    var h = Hinge()
    for d in [114, 113, 114, 112] {
      h.read(Double(d))
      XCTAssertEqual(h.progress, 0)
    }
    h.read(93)
    XCTAssertEqual(h.progress, 0.5, accuracy: 0.001)
    h.read(114)
    XCTAssertEqual(h.progress, 0)
    h.read(75)
    XCTAssertFalse(h.latched)
    h.read(74)
    h.read(115)
    XCTAssertTrue(h.latched)
    XCTAssertEqual(h.progress, 1)
  }
  func testReconnection() {
    var h = Hinge()
    h.read(112)
    h.read(94)
    h.read(nil)
    h.read(60)
    XCTAssertNil(h.target)
    XCTAssertFalse(h.latched)
    h.read(67)
    XCTAssertEqual(h.target, 40)
    h.read(41)
    XCTAssertFalse(h.latched)
    h.read(40)
    XCTAssertTrue(h.latched)
  }
  func testRepeatedFoldConservesArea() throws {
    var faces = [Face.a4]
    for i in 0..<9 {
      let pivot = faces.flatMap(\.points).centerOfBounds
      let line = Axis(pivot, pivot + V(1, 0).rotated(Double(i) * 1.27))
      let fold = try XCTUnwrap(Fold(faces, around: line))
      faces = fold.finished
      XCTAssertEqual(faces.map { $0.points.area }.reduce(0, +), 210 * 297, accuracy: 0.0001)
      for f in faces {
        XCTAssertEqual(f.material.area, f.points.area, accuracy: 1e-6)
        XCTAssertTrue(f.points.allSatisfy { line.distance($0) <= 1e-6 })
      }
    }
  }
  func testTopFlapAndJoinedEdge() throws {
    let half = try XCTUnwrap(Fold([.a4], around: middle))
    XCTAssertEqual(half.scored[0].scores.count, 1)
    XCTAssertEqual(half.finished.map(\.back), [false, true])
    let free = Axis(V(55, 100), V(55, -100))
    let dogEar = try XCTUnwrap(Fold(half.finished, around: free, topAt: V(80, 0)))
    XCTAssertEqual(dogEar.flap.count, 1)
    let joined = try XCTUnwrap(Fold(half.finished, around: free.reversed, topAt: V(30, 0)))
    XCTAssertEqual(joined.flap.count, 2)
    let both = try XCTUnwrap(Fold(half.finished, around: free))
    XCTAssertEqual(both.finished.map(\.back), [false, true, false, true])
  }
  func testCreasesSurviveMultipleUnfolds() throws {
    var history = [[Face]]()
    let half = try XCTUnwrap(Fold([.a4], around: middle))
    half.record(on: [.a4], history: &history)
    let cross = try XCTUnwrap(Fold(half.finished, around: Axis(.zero, V(1, 0))))
    cross.record(on: half.finished, history: &history)
    XCTAssertEqual(history[0][0].scores.count, 3)
    let marks = history[0][0].scores.dropFirst()
    let centers = marks.map { $0.midpoint.x }.sorted()
    XCTAssertEqual(centers[0], -52.5, accuracy: 1e-7)
    XCTAssertEqual(centers[1], 52.5, accuracy: 1e-7)
    XCTAssertTrue(marks.allSatisfy { abs($0.midpoint.y) < 1e-7 })
  }

  func testDegenerateAndLift() {
    XCTAssertNil(Fold([.a4], around: Axis(.zero, .zero)))
    XCTAssertNil(Fold([.a4], around: Axis(V(105, 0), V(105, 1))))
    XCTAssertEqual(middle.lift(V(-80, 53), radians: .pi / 2).height, 80, accuracy: 1e-8)
    XCTAssertEqual(middle.lift(V(-80, 53), radians: .pi).point, V(80, 53))
  }
}
