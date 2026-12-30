import XCTest
import simd

@testable import PaperCore

final class SpatialTests: XCTestCase {
  func checkSheet(_ faces: [Face], area: Double, file: StaticString = #filePath, line: UInt = #line)
  {
    XCTAssertEqual(
      faces.map { $0.points.area }.reduce(0, +), area, accuracy: 1e-5, file: file, line: line)
    for f in faces {
      for i in f.material.indices {
        let v = f.material[i]
        let world = f.vertices[i]
        for g in faces where g.material.encloses(v) {
          let t = g.transfer(Segment(v, v), toMaterial: false)
          let joint = g.plane.point(t.a)
          XCTAssertLessThan(
            simd_distance(world, joint), 1e-5, "Loose joint at \(v) \(world) vs \(joint)",
            file: file, line: line)
        }
      }
    }
  }
  func testCraneStaysConnected() {
    continueAfterFailure = false
    for i in 0...64 {
      let f = Crane.faces(at: Double(i) / 8)
      checkSheet(f, area: 39200)
    }
  }
  func testRaisedFlap() throws {
    let up = try XCTUnwrap(Bend([.a4], in: Frame(), around: Axis(.zero, V(0, 1))))
    let f = up.finish(.pi / 2)
    XCTAssertEqual(f[1].vertices.map(\.z).max()!, 105, accuracy: 1e-6)
    let second = try XCTUnwrap(Bend(f, in: f[1].plane, around: Axis(V(-50, 0), V(-50, 1))))
    let folded = second.finish(.pi / 3)
    checkSheet(folded, area: 62370)
    XCTAssertEqual(folded.count, 3)
    let data = try JSONEncoder().encode(folded)
    let restored = try JSONDecoder().decode([Face].self, from: data)
    XCTAssertEqual(restored.flatMap(\.vertices), folded.flatMap(\.vertices))
    XCTAssertNil(Bend(f, in: Frame(), around: Axis(.zero, V(1, 0))))
  }
  func testPickingAnOverlappingTipKeepsOtherLayerStill() throws {
    let half = try XCTUnwrap(Bend([.a4], in: Frame(), around: Axis(.zero, V(0, 1))))
    let stack = half.finish(.pi)
    let cut = Axis(V(75, 148.5), V(105, 118.5))
    let seed = V(95, 140)
    let both = try XCTUnwrap(Bend(stack, in: Frame(), around: cut))
    XCTAssertEqual(both.flap.count, 2)
    XCTAssertEqual(both.guide.count, 1)
    for back in [false, true] {
      for under in [false, true] {
        let chosen = try XCTUnwrap(
          Bend(stack, in: Frame(), around: cut, topAt: seed, underneath: under, farSide: back))
        XCTAssertEqual(chosen.flap.count, 1)
        XCTAssertEqual(chosen.flap[0].back, !back)
        XCTAssertEqual(chosen.fixed.count, 2)
        XCTAssertTrue(
          chosen.raised(.pi / 2)[0].vertices.contains { under ? $0.z < -10 : $0.z > 10 })
        checkSheet(chosen.finish(.pi / 2), area: 62370)
        checkSheet(chosen.finish(.pi), area: 62370)
        var history = [[Face]]()
        chosen.record(on: stack, history: &history)
        XCTAssertEqual(history.last?.flatMap(\.scores).count, 1)
      }
    }
  }
  func testOpenedCraneMarks() {
    let first = Crane.marks(through: 1)
    XCTAssertFalse(first.isEmpty)
    XCTAssertTrue(first.allSatisfy { abs($0.a.y) + abs($0.b.y) < 1e-6 })
    let all = Crane.marks(through: 8)
    XCTAssertGreaterThan(all.count, first.count)
    XCTAssertEqual(Crane.score([.square], with: all).first?.scores.count, all.count)
  }

  func testReopeningReturnsToFlat() {
    var s = Stroke()
    s.read(110, at: 0)
    s.read(89, at: 0.1)
    s.read(98, at: 0.3)
    XCTAssertLessThan(s.travel, 0.5)
    s.read(110, at: 0.5)
    XCTAssertFalse(s.ready)
    XCTAssertEqual(s.travel, 0)
  }

  func testSteadyPartialLock() {
    var s = Stroke()
    s.read(110, at: 0)
    for i in 0...60 {
      s.read(89 + Double(i % 2), at: Double(i) / 10)
      if i < 30 { XCTAssertNil(s.remaining) }
      if i == 30 { XCTAssertEqual(s.remaining, 3) }
      if i == 40 { XCTAssertEqual(s.remaining, 2) }
      if i == 50 { XCTAssertEqual(s.remaining, 1) }
      if i < 60 { XCTAssertFalse(s.ready) }
    }
    XCTAssertTrue(s.ready)
    s.read(110, at: 6.1)
    XCTAssertEqual(s.travel, 0.5, accuracy: 1e-7)
  }

  func testMotionAndDisconnectCancelCountdown() {
    var s = Stroke()
    s.read(110, at: 0)
    for i in 0...50 { s.read(89, at: Double(i) / 10) }
    XCTAssertNotNil(s.remaining)
    s.read(92, at: 5.1)
    XCTAssertNil(s.remaining)
    s.read(92, at: 15)
    XCTAssertFalse(s.ready)
    for i in 150...192 { s.read(92, at: Double(i) / 10) }
    XCTAssertNotNil(s.remaining)
    s.read(nil, at: 19.3)
    XCTAssertNil(s.remaining)
    XCTAssertEqual(s.travel, 0)
    s.read(110, at: 19.4)
    s.read(70, at: 19.5)
    XCTAssertTrue(s.ready)
    XCTAssertEqual(s.travel, 1)
  }
}
