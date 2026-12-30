import AppKit

final class PaperWindow: NSWindow {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { true }
}

final class Application: NSObject, NSApplicationDelegate {
  var window: PaperWindow!
  var desk: DeskView!
  @MainActor private lazy var about = AboutWindow()

  @MainActor @objc private func showAbout(_ sender: Any?) {
    about.makeKeyAndOrderFront(sender)
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    guard let screen = NSScreen.main else { return }
    let frame = screen.visibleFrame
    window = PaperWindow(
      contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = false
    window.isMovable = false
    window.isReleasedWhenClosed = false
    window.acceptsMouseMovedEvents = true
    window.animationBehavior = .none
    desk = DeskView(frame: NSRect(origin: .zero, size: frame.size))
    desk.offerFirstTour()
    window.contentView = desk
    setupMenus()
    window.makeKeyAndOrderFront(nil)
    window.makeFirstResponder(desk)
    NSApp.activate()
  }
  func applicationDidChangeScreenParameters(_ notification: Notification) {
    guard let frame = (window?.screen ?? NSScreen.main)?.visibleFrame, let desk else { return }
    desk.resizeDesk(to: frame.size)
    window.setFrame(frame, display: true)
  }
  func applicationDidResignActive(_ notification: Notification) { desk?.pause() }
  func applicationWillTerminate(_ notification: Notification) { desk?.save() }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

  private func setupMenus() {
    let bar = NSMenu()
    func menu(_ name: String) -> NSMenu {
      let m = NSMenu(title: name)
      let item = bar.addItem(withTitle: name, action: nil, keyEquivalent: "")
      item.submenu = m
      return m
    }
    let app = menu("Foldy")
    app.addItem(withTitle: "About Foldy", action: #selector(showAbout(_:)), keyEquivalent: "")
      .target = self
    app.addItem(.separator())
    app.addItem(
      withTitle: "Hide Foldy", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    app.addItem(
      withTitle: "Quit Foldy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    func add(_ menu: NSMenu, _ title: String, _ key: String, _ action: Selector) {
      menu.addItem(withTitle: title, action: action, keyEquivalent: key).target = desk
    }
    let paper = menu("Paper")
    add(paper, "New Sheet", "n", #selector(DeskView.newPaper))
    add(paper, "New Square Sheet", "s", #selector(DeskView.newSquare))
    add(paper, "Switch Sheet", "]", #selector(DeskView.switchSheet))
    add(paper, "Discard Sheet", "\u{8}", #selector(DeskView.discard))
    paper.addItem(.separator())
    add(paper, "Undo", "z", #selector(DeskView.undoAction))
    add(paper, "Unfold and Keep Crease", "u", #selector(DeskView.unfold))
    add(paper, "Flip Sheet", "f", #selector(DeskView.flip))
    add(paper, "Fold Over or Under", "b", #selector(DeskView.toggleDirection))
    add(paper, "Toggle Selected Flap", "t", #selector(DeskView.toggleFlap))
    add(paper, "Return Marker to Desk", "m", #selector(DeskView.resetMarker))
    let view = menu("View")
    add(view, "Center and Fit", "0", #selector(DeskView.fit))
    add(view, "Zoom In", "=", #selector(DeskView.zoomIn))
    add(view, "Zoom Out", "-", #selector(DeskView.zoomOut))
    let help = menu("Help")
    add(help, "Paper Airplane Tour", "p", #selector(DeskView.startTour))
    add(help, "Folding Guide", "/", #selector(DeskView.toggleHelp))
    NSApp.mainMenu = bar
  }
}

let app = NSApplication.shared
let delegate = Application()
app.setActivationPolicy(.regular)
app.delegate = delegate
app.run()
