import XCTest

@testable import PaperCore

final class MarkerTests: XCTestCase {
  let size = V(1280, 800)
  func testShortTugAndRemoval() {
    var m = Marker(size: size)
    let home = m.cap.center
    XCTAssertEqual(m.hit(home), .cap)
    XCTAssertEqual(m.hit(m.barrel.center), .barrel)
    m.grab(.cap, at: home, time: 0, lifted: false)
    m.move(to: home - m.barrel.axis * 28, time: 0.04, size: size)
    XCTAssertFalse(m.writes)
    XCTAssertTrue(m.capped)
    XCTAssertGreaterThan((home - m.cap.center).length, 10)
    m.release(time: 0.1, size: size)
    for _ in 0..<90 { m.step(dt: 1 / 60, size: size) }
    XCTAssertEqual((m.cap.center - home).length, 0, accuracy: 0.001)
    m.grab(.cap, at: home, time: 2, lifted: false)
    XCTAssertEqual(m.move(to: home - m.barrel.axis * 55, time: 2.05, size: size), .opened)
    m.release(time: 2.06, size: size)
    XCTAssertFalse(m.capped)
    let position = m.cap.center
    m.step(dt: 0.05, size: size)
    XCTAssertGreaterThan((position - m.cap.center).length, 1)
    for _ in 0..<180 { m.step(dt: 1 / 60, size: size) }
    XCTAssertFalse(m.moving)
    XCTAssertTrue(m.cap.center.y > 0)
    m.grab(.cap, at: m.cap.center, time: 7, lifted: false)
    m.move(to: m.tip, time: 7.1, size: size)
    XCTAssertTrue(m.nearTip)
    XCTAssertEqual(m.release(time: 7.2, size: size), .closed)
    XCTAssertTrue(m.capped)
  }
  func testWritingNeedsAnOpenHeldMarker() {
    var m = Marker(size: size)
    m.grab(.barrel, at: m.barrel.center, time: 0, lifted: false)
    XCTAssertFalse(m.writes)
    m.release(time: 0, size: size)
    m.grab(.cap, at: m.cap.center, time: 1, lifted: false)
    m.move(to: m.cap.center - m.barrel.axis * 80, time: 1.1, size: size)
    m.release(time: 1.2, size: size)
    XCTAssertFalse(m.writes)
    m.grab(.barrel, at: m.barrel.center, time: 2, lifted: false)
    XCTAssertTrue(m.writes)
    let previous = m.tip
    m.move(to: m.barrel.center + V(-100, 45), time: 2.04, size: size)
    XCTAssertEqual((m.tip - previous).x, -100, accuracy: 1e-6)
    m.lift(true)
    XCTAssertFalse(m.writes)
    m.lift(false)
    XCTAssertTrue(m.writes)
    m.release(time: 2.08, size: size)
    XCTAssertFalse(m.writes)
  }
  func testTipReachesTopEdgeAndBarrelSettlesBack() {
    var m = Marker(size: size)
    m.grab(.cap, at: m.cap.center, time: 0, lifted: false)
    m.move(to: m.cap.center - m.barrel.axis * 70, time: 0.08, size: size)
    m.release(time: 0.5, size: size)
    let neck = m.barrel.point(-92)
    m.grab(.barrel, at: neck, time: 1, lifted: false)
    let target = V(490, size.y - 50)
    m.move(to: neck + (target - m.tip), time: 1.3, size: size)
    XCTAssertLessThan((target - m.tip).length, 0.01)
    m.release(time: 1.4, size: size)
    for _ in 0..<60 { m.step(dt: 1 / 60, size: size) }
    XCTAssertFalse(m.moving)
    XCTAssertLessThan(m.barrel.point(110).y, size.y)
  }

  func testInkMaterialCoordinates() throws {
    let half = try XCTUnwrap(Bend([.a4], in: Frame(), around: Axis(.zero, V(0, 1))))
    let uv = V(-30, 20)
    var ink = InkStroke(at: uv, back: true)
    ink.append(V(-32, 27))
    for angle in [Double.pi / 3, .pi] {
      let face = half.finish(angle).last!
      let local = face.localCoordinate(at: uv)
      XCTAssertLessThan((face.paperCoordinate(at: local) - uv).length, 1e-6)
      XCTAssertTrue(face.points.encloses(local))
      if angle == .pi { XCTAssertEqual(local.x, 30, accuracy: 1e-6) }
    }
    let saved = try JSONEncoder().encode(ink)
    let restored = try JSONDecoder().decode(InkStroke.self, from: saved)
    XCTAssertEqual(restored.points, ink.points)
    XCTAssertTrue(restored.back)
  }
}
