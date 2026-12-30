import AppKit
import PaperCore
import simd

private enum Drag {
  case marker(right: Bool)
  case tap(V, shift: Bool, option: Bool)
  case pencil(Frame, V, V, Bend?)
  case preview(V)
  case orbit(V)
  case hand(V)
  case rotate(V, Double)
}

private struct Crease {
  var plan: Bend
  var top: Bool
  var seed: V
  var stroke = Stroke()
  var spring = Spring()
}

private enum Target {
  case barrel, cap, tourButton, restart, tourCard, bin, stack, status, guide, paper, unfold,
    preview, none
}

final class DeskView: NSView {
  override var acceptsFirstResponder: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  private var marker: Marker
  private var writing = WritingSession()
  private var desk: Desk
  private var history: [Desk] = []
  private var crease: Crease?
  private var canOpen: Bool {
    if let lesson { return lesson == .open }
    return !desk.current.unfolds.isEmpty || (desk.current.craneStep ?? 0) > 0
  }
  private var unfoldRect: CGRect { CGRect(x: 24, y: 21, width: 121, height: 36) }
  private var drag: Drag?
  private var anchor: (plane: Frame, point: V)?
  private var previewOrigin: V?
  private var previewRect: CGRect { FoldPreview.frame(in: bounds, origin: previewOrigin) }
  private var previewPlan: Bend? {
    if case .pencil(_, _, _, let plan) = drag { return plan }
    return crease?.plan
  }
  private var previewVisible: Bool {
    lesson == nil && !helpOpen && previewPlan != nil
  }
  private var space = false
  private var helpOpen = false
  private var hover = Target.none
  private var tossed = false
  private var lift = Spring()
  private var velocity = V.zero
  private var lastMove = 0.0
  private var lastTick = 0.0
  private var arrival = 0.0
  private var toast = ""
  private var toastUntil = 0.0
  private var lastSave = 0.0
  private var dirty = false
  private var angle: Double?
  private var tipExpiry = ProcessInfo.processInfo.systemUptime + 9
  private var compact = false
  private var connected = false
  private var lastProbe = 0.0
  private var reading = false
  private let queue = DispatchQueue(label: "Foldy.lid")
  private lazy var sensor = LidSensor()
  private var timer: Timer?
  private var now: Double { ProcessInfo.processInfo.systemUptime }
  private var stack: V { V(bounds.maxX - 56, 147) }
  private var bin: V { V(bounds.maxX - 56, 57) }
  private var helpRect: CGRect { CGRect(x: bounds.midX - 199, y: 75, width: 398, height: 534) }

  override init(frame: NSRect) {
    marker = Marker(size: V(frame.width, frame.height))
    desk = Desk.restore(frame)
    super.init(frame: frame)
    let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.tick() }
    self.timer = timer
    RunLoop.main.add(timer, forMode: .common)
  }
  required init?(coder: NSCoder) { fatalError() }
  deinit { timer?.invalidate() }

  private var message: String {
    if !toast.isEmpty { return toast }
    if helpOpen { return "Close folding guide" }
    if marker.held != nil || (markerHover != nil && drag == nil) {
      if marker.nearTip && marker.held != nil && !marker.writes { return "Release to recap" }
      if marker.held == .cap || (marker.held == nil && hover == .cap) {
        return marker.capped
          ? "Pull the cap away from the barrel" : "Drag the cap onto the tip to recap"
      }
      if marker.capped { return "Drag to move   ·   Pull off the black cap to write" }
      if crease != nil { return "Esc to clear the crease before writing" }
      if marker.held == .barrel && !marker.writes { return "Tip lifted   ·   Move without ink" }
      return "Drag to write   ·   Space or right-drag to lift   ·   ⌘ Z to undo"
    }
    if hover == .bin { return drag == nil ? "Discard sheet" : "Release to discard" }
    if hover == .stack { return "New A4 sheet" }
    if crease?.stroke.remaining != nil { return "Hold still to lock   ·   Move the lid to cancel" }
    if let step = lesson {
      if connected && angle == nil { return "Lid sensor unavailable" }
      if step == .complete { return "Return to keep your plane" }
      if crease != nil || anchor != nil { return "Esc to cancel crease" }
      return "Airplane tour   ·   Esc to exit"
    }
    if case .orbit = drag { return "3D view   ·   ⌘ 0 to reset" }
    if case .preview = drag { return "Move preview" }
    if case .pencil = drag { return "Release to set the crease" }
    if anchor != nil { return "Shift-click the other end   ·   Esc to cancel" }
    if !connected { return "Looking for the lid sensor…" }
    if angle == nil { return "Lid sensor unavailable  ·  Click for controls" }
    if let c = crease {
      let degrees = Int((c.stroke.travel * 180).rounded())
      if c.stroke.ready { return "\(degrees)° set   ·   Reopen the lid" }
      guard let goal = c.stroke.hinge.target else { return "Open the lid a little farther" }
      let side = c.top ? (c.plan.farSide ? "Back flap" : "Selected flap") : "All layers"
      let way = c.plan.underneath ? "Under" : "Over"
      if c.stroke.travel > 0 {
        return
          "\(degrees)° bend   ·   Reopen to flatten   ·   Hold still to lock   ·   Full fold at \(Int(goal))°"
      }
      return "\(side)   ·   \(way) (B)   ·   Click tip   ·   Lower to \(Int(goal))°"
    }
    if space || drag != nil { return "Move paper   ·   Drop on bin to discard" }
    if compact && hover != .status { return "" }
    if let bend = desk.current.lastAngle {
      return "\(Int(bend.rounded()))° held   ·   Drag for 3D   ·   U to unfold"
    }
    return "⇧ Drag to crease   ·   Drag for 3D   ·   Pull cap to write   ·   P for airplane"
  }
  private var statusRect: CGRect {
    let width =
      message.isEmpty
      ? 107
      : ceil(
        message.size(withAttributes: [.font: NSFont.systemFont(ofSize: 12.5, weight: .medium)])
          .width) + 136
    return CGRect(x: floor(bounds.midX - width / 2), y: 21, width: width, height: 36)
  }

  private func target(_ p: V) -> Target {
    if helpOpen && helpRect.contains(p.cg) { return .guide }
    if let part = marker.hit(p) { return part == .barrel ? .barrel : .cap }
    if lesson != nil {
      if AirplaneTour.button(in: bounds).contains(p.cg) { return .tourButton }
      if lesson != .complete && AirplaneTour.restart(in: bounds).contains(p.cg) { return .restart }
      if AirplaneTour.card(in: bounds).contains(p.cg) { return .tourCard }
      if nearDot(p) != nil { return .paper }
    }
    if previewVisible && previewRect.contains(p.cg) { return .preview }
    if canOpen && crease == nil && anchor == nil && unfoldRect.contains(p.cg) { return .unfold }
    if statusRect.contains(p.cg) { return .status }
    if (p - bin).length < 34 { return .bin }
    if (p - stack).length < 38 { return .stack }
    if desk.current.isolated { return desk.current.contains(p) ? .paper : .none }
    if desk.sheets.contains(where: { !$0.isolated && $0.contains(p) }) { return .paper }
    return .none
  }
  private func note(_ text: String, duration: Double = 2) {
    toast = text
    toastUntil = now + duration
    needsDisplay = true
  }
  private func checkpoint() {
    history.append(desk)
    if history.count > 32 { history.removeFirst() }
    changed()
  }
  private func changed() {
    dirty = true
    lastSave = now
    needsDisplay = true
  }
  func save() {
    guard dirty else { return }
    do {
      try desk.save()
      dirty = false
    } catch {
      note("Couldn’t save this desk")
      lastSave = now + 10
    }
  }
  func pause() {
    stopMarker()
    space = false
    anchor = nil
    drag = nil
    velocity = .zero
    if crease?.stroke.ready == true {
      commit()
    } else {
      crease?.stroke = Stroke()
      crease?.spring = Spring()
    }
    angle = nil
    connected = false
    desk.current.constrain(bounds)
    save()
    needsDisplay = true
  }
  func resizeDesk(to size: CGSize) {
    let delta = V(size.width - bounds.width, size.height - bounds.height) * 0.5
    frame.size = size
    marker.resize(deskSize)
    for i in desk.sheets.indices {
      desk.sheets[i].center = desk.sheets[i].center + delta
      desk.sheets[i].constrain(bounds)
    }
    needsDisplay = true
  }

  private func poll(_ t: Double) {
    let interval =
      !connected ? 0 : (angle == nil ? 1 : (crease == nil ? 0.2 : 0.022))
    guard !reading, t - lastProbe >= interval else { return }
    reading = true
    lastProbe = t
    let sensor = self.sensor
    queue.async { [weak self] in
      let value = sensor.read()
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.reading = false
        guard NSApp.isActive else { return }
        if !self.connected || self.angle != value { self.needsDisplay = true }
        self.connected = true
        self.angle = value
        self.readStroke(value)
      }
    }
  }

  private var lastPointer: V?
  private func tick() {
    guard let window else { return }
    let t = now
    let dt = min(0.06, t - lastTick)
    lastTick = t
    let point = V(window.mouseLocationOutsideOfEventStream)
    if point != lastPointer || needsDisplay || drag != nil {
      lastPointer = point
      let item = target(point)
      let ignore = item == .none && drag == nil
      if window.ignoresMouseEvents != ignore { window.ignoresMouseEvents = ignore }
      if hover != item {
        hover = item
        needsDisplay = true
      }
      if NSApp.isActive && !ignore {
        switch drag {
        case .marker, .hand, .orbit, .preview: NSCursor.closedHand.set()
        case .pencil: NSCursor.crosshair.set()
        default:
          if item == .paper {
            let drawing =
              NSEvent.modifierFlags.contains(.shift) && (lesson == nil || nextLine != nil) && !space
            (drawing ? NSCursor.crosshair : NSCursor.openHand).set()
          } else if item == .preview || markerHover != nil {
            NSCursor.openHand.set()
          } else {
            NSCursor.pointingHand.set()
          }
        }
      }
    }
    guard NSApp.isActive else { return }
    poll(t)
    if marker.moving {
      marker.step(dt: dt, size: deskSize)
      needsDisplay = true
    }
    if !compact && t > tipExpiry {
      compact = true
      needsDisplay = true
    }
    if dirty && t - lastSave > 0.6 && drag == nil { save() }
    if !toast.isEmpty && t > toastUntil {
      toast = ""
      needsDisplay = true
    }
    if arrival > 0 {
      arrival = max(0, arrival - dt * 2.7)
      needsDisplay = true
    }
    if var c = crease, c.spring.value != c.stroke.travel || c.spring.velocity != 0 || c.stroke.ready
    {
      c.spring.step(to: c.stroke.travel, dt: dt, rate: 33)
      crease = c
      if c.stroke.ready && abs(c.spring.value - c.stroke.travel) < 0.003 { commit() }
      needsDisplay = true
    }
    let lifting: Double
    if case .hand = drag { lifting = 1 } else { lifting = 0 }
    if lift.value != lifting {
      lift.step(to: lifting, dt: dt)
      needsDisplay = true
    }
    if velocity.length > 5 && drag == nil {
      desk.current.center = desk.current.center + velocity * dt
      desk.current.constrain(bounds)
      velocity = velocity * exp(-16 * dt)
      changed()
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let g = NSGraphicsContext.current?.cgContext else { return }
    g.clear(dirtyRect)
    let ink = Ink(g: g)
    for (index, sheet) in desk.sheets.enumerated() {
      if index != desk.active {
        if desk.current.isolated || sheet.isolated { continue }
        ink.draw(sheet)
        continue
      }
      var stroke: Segment?
      if case .pencil(let plane, let a, let b, _) = drag {
        stroke = Segment(sheet.project(a, on: plane), sheet.project(b, on: plane))
      }
      var display = sheet
      if let c = crease, c.spring.value > 0 {
        display = tilted(sheet, amount: c.spring.value, axis: c.plan.axis, basis: c.plan.basis)
      }
      ink.saved {
        if arrival > 0 {
          let u = arrival * arrival * (3 - 2 * arrival)
          let pos = sheet.center + (stack - sheet.center) * u
          g.translateBy(x: pos.x, y: pos.y)
          g.scaleBy(x: 1 - 0.9 * u, y: 1 - 0.9 * u)
          g.rotate(by: -0.1 * u)
          g.translateBy(x: -sheet.center.x, y: -sheet.center.y)
        }
        ink.draw(
          display, fold: crease?.plan, angle: (crease?.spring.value ?? 0) * .pi,
          lifting: lift.value, stroke: stroke, topOnly: crease?.top ?? false)
      }
    }
    if let c = crease, let seconds = c.stroke.remaining, !helpOpen {
      let display = tilted(
        desk.current, amount: c.spring.value, axis: c.plan.axis, basis: c.plan.basis)
      let mid = c.plan.guide.first?.midpoint ?? c.plan.axis.point
      let p = display.project(mid, on: c.plan.basis)
      var ball = V(
        min(bounds.maxX - 35, max(35, p.x + 50)), min(bounds.maxY - 35, max(100, p.y + 38)))
      if lesson != nil && AirplaneTour.card(in: bounds).insetBy(dx: -28, dy: -28).contains(ball.cg)
      {
        ball.x = AirplaneTour.card(in: bounds).maxX + 34
      }
      if previewVisible && previewRect.insetBy(dx: -30, dy: -30).contains(ball.cg) {
        ball.x = previewRect.midX > bounds.midX ? previewRect.minX - 34 : previewRect.maxX + 34
      }
      ink.countdown(seconds, at: ball)
    }
    if let anchor {
      let dot = desk.current.project(anchor.point, on: anchor.plane)
      ink.guide(dot, dot)
    }
    if previewVisible {
      if let plan = previewPlan {
        ink.preview(FoldPreview(sheet: desk.current, plan: plan), in: previewRect)
      }
    }
    if let step = lesson, !helpOpen {
      if let line = nextLine, crease == nil {
        ink.tourTarget(desk.current.screen(line.a.xyz), desk.current.screen(line.b.xyz))
      }
      ink.tourCard(
        in: bounds, step: step, prompt: prompt(for: step), hover: hover == .tourButton,
        restartHover: hover == .restart)
    }
    if canOpen && crease == nil && anchor == nil {
      ink.card(unfoldRect, radius: 18)
      ink.label(
        "↶   Unfold    U", V(unfoldRect.midX, unfoldRect.midY), size: 13,
        color: hover == .unfold ? NSColor(rgb: 0xbfe3fd) : .white, centered: true)
    }
    ink.stack(at: stack, hover: hover == .stack)
    ink.basket(at: bin, hover: hover == .bin, full: tossed)
    ink.status(statusRect, angle: angle, message: message, guide: helpOpen)
    ink.marker(marker, hover: markerHover)
    if helpOpen { ink.help(helpRect) }
  }

  // Drafts are inert until release. The exact same plan drives the miniature
  // and the accepted crease, including the smaller-side default.
  private func draft(_ a: V, _ b: V, on basis: Frame) -> Bend? {
    guard (a - b).length * desk.current.scale > 6 else { return nil }
    if let lesson, !lesson.matches(a, b) { return nil }
    let axis = Axis(a, b)
    let reverse = desk.current.camera.vector(basis.z).z < 0
    // Count attached raised panels too. The second wing looks larger than
    // the body in projection, but is smaller than the body plus the first wing.
    guard let plan = Bend(desk.current.faces, in: basis, around: axis, reverse: reverse) else {
      return nil
    }
    if plan.flap.reduce(0, { $0 + $1.points.area }) > plan.fixed.reduce(0, { $0 + $1.points.area })
      + 1e-5
    {
      return Bend(desk.current.faces, in: basis, around: axis.reversed, reverse: reverse)
    }
    return plan
  }

  private func arm(_ draft: Bend?) {
    guard let plan = draft else {
      note(
        lesson == nil
          ? "Draw a line across one panel, clear of raised flaps"
          : "Try again   ·   Start and end on the blue dots")
      return
    }
    let seed =
      plan.flap.filter { plan.basis.parallelPlane($0.plane) }.flatMap(\.points)
      .max { plan.axis.distance($0) < plan.axis.distance($1) } ?? plan.axis.point
    accept(plan, top: false, seed: seed)
  }

  private func setSide(
    _ line: Axis, on basis: Frame, top: Bool, seed: V, underneath: Bool = false,
    farSide: Bool = false
  ) {
    let reverse = desk.current.camera.vector(basis.z).z < 0
    guard
      let plan = Bend(
        desk.current.faces, in: basis, around: line, topAt: top ? seed : nil, reverse: reverse,
        underneath: underneath, farSide: farSide)
    else {
      note("That line pulls on a raised flap   ·   Try a different crease")
      return
    }
    accept(plan, top: top, seed: seed)
  }

  private func accept(_ plan: Bend, top: Bool, seed: V) {
    guard plan.fixed.count + plan.flap.count <= 1024 else {
      note("Too many layers for this fold")
      return
    }
    anchor = nil
    crease = Crease(plan: plan, top: top, seed: seed)
    lastProbe = 0
    toast = ""
    needsDisplay = true
  }

  private func tilted(_ sheet: Sheet, amount: Double, axis: Axis, basis: Frame) -> Sheet {
    // Ease the view off-axis on the first bend so even a vertical flap stays visible.
    guard lesson == nil, sheet.view == nil, amount > 0, amount < 1 else { return sheet }
    var result = sheet
    let direction = sheet.camera.vector(basis.vector(axis.normal.xyz)).xy2
    result.orbit(direction * (36 * sin(amount * .pi)))
    return result
  }

  private func commit() {
    guard let c = crease, c.stroke.ready else { return }
    let travel = c.stroke.travel
    if let step = lesson, !step.accepts(travel: travel) {
      crease?.stroke = Stroke()
      note(
        step.wing
          ? "Reopen and try again   ·   Aim for a 90° wing"
          : "Reopen and try again   ·   Lower to the target angle", duration: 2.5)
      return
    }
    checkpoint()
    var sheet = tilted(desk.current, amount: travel, axis: c.plan.axis, basis: c.plan.basis)
    c.plan.record(on: sheet.faces, history: &sheet.unfolds)
    sheet.faces = c.plan.finish(travel * .pi)
    sheet.lastAngle = travel * 180
    sheet.constrain(bounds)
    desk.current = sheet
    crease = nil
    drag = nil
    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    if lesson != nil {
      advanceTour()
      note("Fold set   ·   Reopen your lid", duration: 1.6)
    } else {
      note("\(Int((180*travel).rounded()))° held   ·   Drag for 3D   ·   U to unfold", duration: 3)
    }
  }

  private var lesson: AirplaneStep? { desk.current.lesson }
  private var nextLine: Segment? { lesson?.line }
  private var lessonBlocked: TourPrompt? {
    guard let step = lesson, step.line != nil else { return nil }
    if desk.current.camera.z.z < 0.45 {
      return TourPrompt(["⌘", "0"], "Reset the camera to see both dots from the front.")
    }
    guard let c = crease else { return nil }
    if c.top { return TourPrompt(["T"], "Switch back to all layers for this fold.") }
    if !step.correctSide(c.plan.axis) || c.plan.reverse {
      return TourPrompt(["Esc"], "Cancel this line, then trace the dots again.")
    }
    if c.plan.underneath != (step == .spine) {
      return step == .spine
        ? TourPrompt(["B"], "Fold underneath so the two wings spread apart.")
        : TourPrompt(["B"], "Switch back to folding over the sheet.")
    }
    return nil
  }
  private func prompt(for step: AirplaneStep) -> TourPrompt {
    if let blocked = lessonBlocked { return blocked }
    switch step {
    case .orbit:
      return TourPrompt(
        ["Drag"], "Drag on the paper to turn the camera. Try a short sweep sideways.")
    case .reset:
      return TourPrompt(
        ["⌘", "0"], "Press Command and zero together to center the sheet and face it straight on.")
    case .open:
      return TourPrompt(["U"], "Open the fold. The crease stays on the paper to guide the nose.")
    case .inspect: return TourPrompt(["Drag"], "Drag sideways until you can see the full wingspan.")
    case .complete:
      if marker.capped {
        return TourPrompt(
          ["Pull cap", "Drag"],
          "Pull off the Sharpie’s black cap. Drag the tip over your plane to draw anything you like.")
      }
      return TourPrompt(
        ["Drag", "Space to lift", "⌘ Z to undo"],
        "Drag the Sharpie to draw anything you like. Hold Space to move without ink.")
    default: break
    }
    if let c = crease {
      if connected && angle == nil {
        return TourPrompt(
          ["Lid sensor"], "No hinge reading. Keep Foldy active on a supported MacBook.")
      }
      guard let end = c.stroke.hinge.target, let start = c.stroke.hinge.baseline else {
        return TourPrompt(["Open lid"], "Open the lid to a comfortable working angle.")
      }
      if c.stroke.ready {
        return TourPrompt(["Reopen lid"], "Return the screen to your usual angle.")
      }
      if step.wing {
        let bend = Int((c.stroke.travel * 180).rounded())
        if step.accepts(travel: c.stroke.travel) {
          return TourPrompt(
            ["Hold still", "\(bend)°"],
            c.stroke.remaining == nil
              ? "Hold for 3 seconds, then wait for the countdown before reopening."
              : "Keep the lid still until the circle disappears.")
        }
        if bend > 102 {
          return TourPrompt(["Reopen lid"], "Open the lid slightly to bring the wing back to 90°.")
        }
        let goal = Int(((start + end - 2) / 2).rounded())
        return TourPrompt(
          ["Lower lid", "\(bend)° / 90°"],
          "Lower slowly to about \(goal)° on the lid. Stop when the wing reaches 90°.")
      }
      return TourPrompt(
        ["Lower lid", "\(Int(end))°"],
        "Lower your screen to \(Int(end))° to fold flat, then reopen it. No need to close it.")
    }
    if anchor != nil {
      return TourPrompt(["⇧ Shift", "Click"], "Click the other dot while holding Shift.")
    }
    return TourPrompt(
      ["⇧ Shift", "Drag"],
      step == .center
        ? "Hold Shift and drag from one blue dot to the other to draw your crease."
        : "Trace the dashed line between the dots. Either direction works.")
  }

  private func advanceTour() {
    guard let step = lesson else { return }
    desk.current.lesson = step.next
    toast = ""
    changed()
  }

  private func readStroke(_ value: Double?, at time: Double = ProcessInfo.processInfo.systemUptime)
  {
    guard let current = crease else { return }
    if lessonBlocked != nil || helpOpen || marker.held != nil {
      crease?.stroke.cancelTimer()
    } else {
      let range: ClosedRange<Double>? =
        lesson == nil ? 0...180 : (lesson?.wing == true ? 78...102 : nil)
      crease?.stroke.read(value, at: time, holdRange: range)
    }
    if current.stroke.remaining != crease?.stroke.remaining
      || current.stroke.hinge.target != crease?.stroke.hinge.target
    {
      needsDisplay = true
    }
  }

  private func checkOrbit() {
    if lesson == .orbit && desk.current.camera.z.z < 0.96 {
      advanceTour()
    } else if lesson == .inspect && abs(desk.current.camera.x.z) > 0.64 {
      advanceTour()
    }
  }

  func offerFirstTour(defaults: UserDefaults = .standard) {
    guard !defaults.bool(forKey: AirplaneTour.shownKey) else { return }
    if lesson == nil { startTour() }
    defaults.set(true, forKey: AirplaneTour.shownKey)
  }

  @objc func startTour() {
    guard drag == nil, crease?.stroke.ready != true else { return }
    if lesson != nil { endTour() }
    marker = Marker(size: deskSize)
    clearInteraction()
    var fresh = Sheet(in: bounds)
    fresh.rotation = 0
    fresh.lesson = .orbit
    fresh.solo = true
    checkpoint()
    AirplaneTour.position(&fresh, in: bounds)
    desk.sheets.append(fresh)
    desk.active = desk.sheets.count - 1
    changed()
  }

  private func endTour() {
    guard let step = lesson else { return }
    clearInteraction()
    desk.current.lesson = nil
    // Preserve ordinary undo after graduation without reopening the tutorial.
    for i in history.indices where history[i].current.lesson != nil {
      history[i].current.lesson = nil
    }
    if step != .complete && desk.sheets.count > 1 {
      let practice = desk.sheets.remove(at: desk.active)
      if !practice.unfolds.isEmpty || practice.strokes?.isEmpty == false
        || practice.faces.contains(where: { !$0.scores.isEmpty })
      {
        desk.sheets.insert(practice, at: 0)
      }
      desk.active = desk.sheets.count - 1
    } else {
      note("Airplane ready   ·   Tab to switch sheets")
    }
    changed()
  }

  private func clearInteraction() {
    anchor = nil
    crease = nil
    drag = nil
    helpOpen = false
    arrival = 0
    velocity = .zero
    toast = ""
    needsDisplay = true
  }

  private func nearDot(_ p: V) -> V? {
    guard let line = nextLine else { return nil }
    return [line.a, line.b].first { (desk.current.screen($0.xyz) - p).length <= 15 }
  }

  private func drawingPlane(_ p: V) -> Frame? {
    if nextLine != nil { return Frame() }
    return desk.current.pick(p)
  }

  private var deskSize: V { V(bounds.width, bounds.height) }
  private var markerHover: Marker.Part? {
    switch hover {
    case .barrel: return .barrel
    case .cap: return .cap
    default: return nil
    }
  }
  @objc func resetMarker() {
    guard drag == nil else { return }
    marker = Marker(size: deskSize)
    note("Marker reset   ·   Pull the black cap off")
  }
  private func stopMarker() {
    marker.stop(size: deskSize)
    writing = WritingSession()
    if case .marker = drag { drag = nil }
  }
  private func setLift(_ lift: Bool) {
    guard case .marker(let right) = drag else { return }
    marker.lift(right || lift)
    writing.last = nil
    writing.lastTip = marker.tip
    needsDisplay = true
  }
  private func feedback(_ event: Marker.Feedback?) {
    guard let event else { return }
    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    note(
      event == .opened ? "Uncapped   ·   Drag to write   ·   Space lifts the tip" : "Cap on",
      duration: 1.7)
  }

  /// Sample the nib along the whole event segment, including fast strokes
  /// which enter and leave a sheet between mouse events.
  private func drawToTip() {
    let end = marker.tip
    let start = writing.lastTip ?? end
    writing.lastTip = end
    guard marker.writes, crease == nil else {
      writing.last = nil
      return
    }
    let length = (end - start).length
    let samples = max(1, Int(ceil(length / 2)))
    let first = writing.last == nil && length > 0 ? 0 : 1
    for i in first...samples {
      let p = start + (end - start) * (Double(i) / Double(samples))
      guard let hit = desk.mark(at: p) else {
        writing.last = nil
        continue
      }
      if !writing.recorded {
        checkpoint()
        writing.recorded = true
      }
      let idx = hit.sheet
      if let prev = writing.last, prev.sheet == idx, prev.back == hit.back,
        prev.plane.parallelPlane(hit.plane),
        (prev.uv - hit.uv).length <= simd_distance(prev.world, hit.world) + 0.02,
        let count = desk.sheets[idx].strokes?.count, count > 0
      {
        desk.sheets[idx].strokes?[count - 1].append(hit.uv)
      } else {
        if desk.sheets[idx].strokes == nil { desk.sheets[idx].strokes = [] }
        desk.sheets[idx].strokes?.append(InkStroke(at: hit.uv, back: hit.back))
      }
      writing.last = hit
    }
    if writing.recorded { changed() }
  }

  private func down(_ e: NSEvent, move: Bool) {
    let p = V(convert(e.locationInWindow, from: nil))
    guard crease?.stroke.ready != true else { return }
    velocity = .zero
    arrival = 0
    toast = ""
    needsDisplay = true
    let item = target(p)
    if helpOpen || item == .status {
      toggleHelp()
      return
    }
    if item == .barrel || item == .cap {
      anchor = nil
      drag = .marker(right: move)
      marker.grab(item == .barrel ? .barrel : .cap, at: p, time: now, lifted: space || move)
      writing = WritingSession(lastTip: marker.tip)
      return
    }
    if item == .tourButton {
      endTour()
      return
    }
    if item == .restart {
      startTour()
      return
    }
    if item == .tourCard { return }
    if item == .preview {
      drag = .preview(p - V(previewRect.origin))
      return
    }
    if item == .unfold {
      unfold()
      return
    }
    if item == .stack {
      newPaper()
      return
    }
    if item == .bin {
      discard()
      return
    }
    let picked =
      desk.current.isolated
      ? (item == .paper ? desk.active : nil)
      : desk.sheets.lastIndex(where: { !$0.isolated && $0.contains(p) })
    guard let i = picked else { return }
    if i != desk.active {
      crease = nil
      anchor = nil
      desk.select(i)
      changed()
    }
    if move || space {
      drag = .hand(p)
      lastMove = now
    } else if e.modifierFlags.contains(.command) {
      drag = .rotate(p, desk.current.rotation)
    } else {
      let shift = e.modifierFlags.contains(.shift)
      let option = e.modifierFlags.contains(.option)
      if shift && lesson != nil && (nextLine == nil || desk.current.camera.z.z < 0.45) {
        note("Follow the control shown on the tour card")
        return
      }
      if shift, let start = anchor {
        anchor = nil
        pencil(start.point, on: start.plane, to: p, exact: option)
      } else {
        drag = .tap(p, shift: shift, option: option)
      }
    }
  }

  private func pencil(_ a: V, on plane: Frame, to p: V, exact: Bool) {
    guard let local = desk.current.local(p, on: plane) else { return }
    let b =
      nearDot(p)
      ?? (lesson == nil ? desk.current.snap(local, on: plane, from: a, exact: exact) : local)
    drag = .pencil(plane, a, b, draft(a, b, on: plane))
  }

  private func clicked(_ p: V, shift: Bool, option: Bool) {
    if let c = crease {
      guard c.stroke.travel == 0, let seed = desk.current.local(p, on: c.plan.basis) else { return }
      let axis = c.plan.axis
      setSide(
        axis.distance(seed) > 0 ? axis : axis.reversed, on: c.plan.basis, top: true, seed: seed,
        underneath: c.plan.underneath, farSide: option)
      return
    }
    guard let plane = drawingPlane(p), let local = desk.current.local(p, on: plane) else {
      return
    }
    if lesson != nil {
      if shift, let dot = nearDot(p) {
        anchor = (plane, dot)
      } else if shift {
        note("Start on a blue dot")
      }
      return
    }
    let a = desk.current.snap(local, on: plane, exact: option)
    if let mark = desk.current.onPlane(plane).flatMap(\.scores).first(where: {
      ($0.closest(to: a) - a).length * desk.current.scale < 6
    }) {
      arm(draft(mark.a, mark.b, on: plane))
    } else if shift {
      anchor = (plane, a)
    }
  }

  override func flagsChanged(with event: NSEvent) {
    lastPointer = nil
    super.flagsChanged(with: event)
  }

  override func mouseDown(with e: NSEvent) { down(e, move: false) }
  override func rightMouseDown(with e: NSEvent) { down(e, move: true) }
  override func mouseDragged(with e: NSEvent) {
    let p = V(convert(e.locationInWindow, from: nil))
    switch drag {
    case .marker:
      feedback(marker.move(to: p, time: now, size: deskSize))
      drawToTip()
    case .tap(let start, let shift, let option):
      guard (p - start).length > 3 else { return }
      if shift {
        guard crease?.stroke.travel ?? 0 == 0, let plane = drawingPlane(start),
          let local = desk.current.local(start, on: plane)
        else { return }
        crease = nil
        let a =
          nearDot(start)
          ?? (lesson == nil ? desk.current.snap(local, on: plane, exact: option) : local)
        pencil(a, on: plane, to: p, exact: option)
      } else {
        desk.current.orbit(p - start)
        desk.current.constrain(bounds)
        drag = .orbit(p)
        changed()
      }
    case .preview(let offset):
      previewOrigin = p - offset
    case .hand(let prev):
      let t = now
      let d = p - prev
      desk.current.center = desk.current.center + d
      velocity = velocity * 0.6 + d * (0.4 / max(0.008, t - lastMove))
      drag = .hand(p)
      lastMove = t
      changed()
    case .orbit(let prev):
      desk.current.orbit(p - prev)
      desk.current.constrain(bounds)
      drag = .orbit(p)
      changed()
    case .rotate(let start, let initial):
      let pivot = desk.current.screen(desk.current.pivot)
      let a = start - pivot
      let b = p - pivot
      turn(initial + atan2(b.y, b.x) - atan2(a.y, a.x) - desk.current.rotation)
    case .pencil(let plane, let a, _, _):
      pencil(a, on: plane, to: p, exact: e.modifierFlags.contains(.option))
    case nil: break
    }
    needsDisplay = true
  }
  override func rightMouseDragged(with e: NSEvent) { mouseDragged(with: e) }
  override func mouseUp(with e: NSEvent) {
    let p = V(convert(e.locationInWindow, from: nil))
    let previous = drag
    drag = nil
    switch previous {
    case .marker:
      if marker.writes && !writing.recorded { drawToTip() }
      feedback(marker.release(time: now, size: deskSize))
      writing = WritingSession()
    case .hand:
      if (p - bin).length < 36 {
        velocity = .zero
        desk.current.constrain(bounds)
        discard()
      } else {
        if now - lastMove > 0.075 { velocity = .zero }
        if velocity.length > 950 { velocity = velocity.unit * 950 }
        desk.current.constrain(bounds)
        changed()
      }
    case .orbit: checkOrbit()
    case .pencil(_, _, _, let plan):
      arm(plan)
    case .tap(let start, let shift, let option):
      if (p - start).length <= 3 { clicked(start, shift: shift, option: option) }
    default: break
    }
    needsDisplay = true
  }
  override func rightMouseUp(with e: NSEvent) { mouseUp(with: e) }
  private func turn(_ angle: Double) {
    desk.current.orient(turn: angle, in: bounds)
    changed()
  }
  override func rotate(with e: NSEvent) { if drag == nil { turn(Double(e.rotation) * .pi / 180) } }
  override func scrollWheel(with e: NSEvent) {
    guard drag == nil, hover == .paper else { return }
    let delta = e.scrollingDeltaY + e.scrollingDeltaX
    if e.modifierFlags.contains(.command) {
      zoom(exp(delta * (e.hasPreciseScrollingDeltas ? 0.005 : 0.09)))
    } else {
      turn(delta * (e.hasPreciseScrollingDeltas ? 0.006 : 0.09))
    }
  }
  override func magnify(with e: NSEvent) { zoom(1 + e.magnification) }
  private func zoom(_ factor: Double) {
    guard drag == nil else { return }
    desk.current.orient(factor: factor, in: bounds)
    changed()
  }
  override func keyDown(with e: NSEvent) {
    if e.isARepeat { return }
    if e.keyCode == 53 {
      cancelOperation(nil)
      return
    }
    if marker.held != nil && e.charactersIgnoringModifiers != " " { return }
    switch e.charactersIgnoringModifiers?.lowercased() {
    case " ":
      space = true
      setLift(true)
      needsDisplay = true
    case "\t": switchSheet()
    case "m": resetMarker()
    case "p": startTour()
    case "s": newSquare()
    case "\r" where lesson == .complete: endTour()
    case "b": toggleDirection()
    case "t": toggleFlap()
    case "u": unfold()
    case "f": flip()
    case "?", "/": toggleHelp()
    case "+", "=": zoomIn()
    case "-": zoomOut()
    default: super.keyDown(with: e)
    }
  }
  override func keyUp(with e: NSEvent) {
    if e.charactersIgnoringModifiers == " " {
      space = false
      setLift(false)
      needsDisplay = true
    } else {
      super.keyUp(with: e)
    }
  }
  override func cancelOperation(_ sender: Any?) {
    if marker.held != nil {
      stopMarker()
      needsDisplay = true
      return
    }
    if helpOpen {
      helpOpen = false
    } else if lesson != nil && crease == nil && anchor == nil && drag == nil {
      endTour()
    } else if crease?.stroke.ready != true {
      anchor = nil
      crease = nil
      drag = nil
      velocity = .zero
      desk.current.constrain(bounds)
    }
    toast = ""
    needsDisplay = true
  }
  @objc func toggleHelp() {
    helpOpen.toggle()
    toast = ""
    needsDisplay = true
  }
  @objc func toggleFlap() {
    guard let c = crease, c.stroke.travel == 0 else { return }
    setSide(
      c.plan.axis, on: c.plan.basis, top: !c.top, seed: c.seed, underneath: c.plan.underneath,
      farSide: c.plan.farSide)
  }
  @objc func toggleDirection() {
    guard let c = crease, c.stroke.travel == 0 else { return }
    setSide(
      c.plan.axis, on: c.plan.basis, top: c.top, seed: c.seed, underneath: !c.plan.underneath,
      farSide: c.plan.farSide)
  }
  @objc func zoomIn() { zoom(1.15) }
  @objc func zoomOut() { zoom(1 / 1.15) }
  @objc func fit() {
    guard drag == nil else { return }
    velocity = .zero
    desk.current.rotation = 0
    desk.current.view = nil
    if lesson != nil {
      AirplaneTour.position(&desk.current, in: bounds)
      if lesson == .reset { advanceTour() }
      changed()
      return
    }
    let pts = desk.current.points
    let ctr = desk.current.focus
    let w = pts.map { abs($0.x - ctr.x) * 2 }.max() ?? 210
    let h = pts.map { abs($0.y - ctr.y) * 2 }.max() ?? 297
    desk.current.scale = min(
      14, (bounds.width - 210) / max(w, 1), (bounds.height - 158) / max(h, 1))
    desk.current.center = V(bounds.midX, bounds.midY + 20) - ctr * desk.current.scale
    changed()
  }
  private func beginAction() -> Bool {
    guard drag == nil, crease?.stroke.ready != true else { return false }
    velocity = .zero
    anchor = nil
    crease = nil
    helpOpen = false
    arrival = 0
    toast = ""
    checkpoint()
    return true
  }
  @objc func switchSheet() {
    guard drag == nil, desk.sheets.count > 1 else { return }
    anchor = nil
    crease = nil
    velocity = .zero
    arrival = 0
    desk.select(0)
    changed()
  }
  @objc func newSquare() {
    guard beginAction() else { return }
    var fresh = Sheet(in: bounds)
    fresh.faces = [.square]
    fresh.rotation = 0
    desk.sheets.append(fresh)
    desk.active = desk.sheets.count - 1
    arrival = 1
  }
  @objc func newPaper() {
    guard beginAction() else { return }
    var fresh = Sheet(in: bounds)
    let offset = Double((desk.sheets.count - 1) % 6 + 1)
    fresh.center =
      fresh.center + V((desk.sheets.count.isMultiple(of: 2) ? -1 : 1) * (36 + offset * 10), 0)
    fresh.rotation = 0.03 * (desk.sheets.count.isMultiple(of: 2) ? -1 : 1)
    desk.sheets.append(fresh)
    desk.active = desk.sheets.count - 1
    arrival = 1
  }
  @objc func discard() {
    guard beginAction() else { return }
    desk.sheets.remove(at: desk.active)
    if desk.sheets.isEmpty {
      desk = Desk(bounds)
      arrival = 1
    }
    desk.active = desk.sheets.count - 1
    tossed = true
    note("Sheet discarded   ·   ⌘ Z to restore")
  }
  @objc func undoAction() {
    if crease != nil || anchor != nil {
      cancelOperation(nil)
      return
    }
    if lesson != nil && history.last?.current.lesson == nil {
      note("No earlier tour step to undo")
      return
    }
    guard drag == nil, let last = history.popLast() else { return }
    velocity = .zero
    desk = last
    tossed = false
    arrival = 0
    toast = ""
    changed()
  }
  @objc func flip() {
    guard lesson == nil else {
      note("Keep this side up for the tour")
      return
    }
    guard beginAction() else { return }
    desk.current.flip()
    note("Paper flipped")
  }
  @objc func unfold() {
    if crease != nil || anchor != nil {
      cancelOperation(nil)
      return
    }
    if lesson != nil && lesson != .open {
      note("Use ⌘ Z to retry a tour step")
      return
    }
    guard canOpen else {
      note("No folds to open")
      return
    }
    guard beginAction() else { return }
    if let step = desk.current.craneStep, step > 0, desk.current.unfolds.isEmpty {
      let marks = Crane.marks(through: desk.current.craneFurthest ?? step)
      desk.current.faces = Crane.score(Crane.faces(at: Double(step - 1)), with: marks)
      desk.current.craneStep = step - 1
    } else {
      let open = desk.current.unfolds.removeLast()
      desk.current.faces = open
      desk.current.lastAngle = nil
    }
    desk.current.constrain(bounds)
    if lesson == .open { advanceTour() }
    note("Unfolded   ·   Crease retained")
  }
}
