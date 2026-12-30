import XCTest
import simd

@testable import PaperCore

final class AirplaneTests: XCTestCase {
  func testManualSequence() throws {
    for backwards in [false, true] {
      var sheet = [Face.a4]
      var history = [[Face]]()
      for step in AirplaneStep.allCases {
        if step == .open {
          sheet = try XCTUnwrap(history.popLast())
          XCTAssertEqual(sheet.first?.scores.count, 1)
        }
        guard let line = step.line else { continue }
        XCTAssertTrue(step.matches(line.b, line.a))
        XCTAssertFalse(step.matches(line.a, line.midpoint))
        var axis = backwards ? Axis(line.b, line.a) : Axis(line.a, line.b)

        let split = try XCTUnwrap(Bend(sheet, in: Frame(), around: axis))
        if split.flap.reduce(0, { $0 + $1.points.area }) > split.fixed.reduce(
          0, { $0 + $1.points.area }) + 1e-5
        {
          axis = axis.reversed
        }
        XCTAssertTrue(step.correctSide(axis))
        let bend = try XCTUnwrap(Bend(sheet, in: Frame(), around: axis, underneath: step == .spine))
        var stroke = Stroke()
        stroke.read(110, at: 0)
        XCTAssertFalse(step.accepts(travel: stroke.travel))
        for i in 0...60 { stroke.read(step.wing ? 89 : 70, at: Double(i) / 10) }
        stroke.read(110, at: 6.1)
        XCTAssertTrue(stroke.ready)
        XCTAssertTrue(step.accepts(travel: stroke.travel))
        bend.record(on: sheet, history: &history)
        sheet = bend.finish(stroke.travel * .pi)
        XCTAssertEqual(sheet.map { $0.points.area }.reduce(0, +), 62370, accuracy: 1e-5)
      }
      let pts = sheet.flatMap(\.vertices)
      XCTAssertGreaterThan(pts.map(\.z).max()!, 75)
      XCTAssertLessThan(pts.map(\.z).min()!, -75)
      XCTAssertLessThan(pts.map { abs($0.x) }.max()!, 31)
      XCTAssertEqual(history.count, 7)
    }
  }
  func testPartialWingRequirements() {
    XCTAssertFalse(AirplaneStep.leftWing.accepts(travel: 1))
    XCTAssertFalse(AirplaneStep.rightWing.accepts(travel: 0.2))
    XCTAssertTrue(AirplaneStep.rightWing.accepts(travel: 0.51))
    XCTAssertFalse(AirplaneStep.spine.accepts(travel: 0.51))
    XCTAssertFalse(AirplaneStep.reset.accepts(travel: 1))
  }
}
