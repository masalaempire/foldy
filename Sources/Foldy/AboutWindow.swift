import AppKit
import SwiftUI

@MainActor
final class AboutWindow: NSWindow {
  init() {
    let view = AboutView()
    super.init(
      contentRect: NSRect(x: 0, y: 0, width: 700, height: 442),
      styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    title = "About Foldy"
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    titlebarSeparatorStyle = .none
    isMovableByWindowBackground = true
    isReleasedWhenClosed = false
    let host = NSHostingView(rootView: view)
    host.sizingOptions = []
    contentView = host
    center()
  }

  override func cancelOperation(_ sender: Any?) { performClose(sender) }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
      event.charactersIgnoringModifiers == "w"
    {
      performClose(nil)
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
}

struct AboutView: View {
  @Environment(\.colorScheme) private var scheme
  private let bundle: Bundle
  private let icon: NSImage

  init(bundle: Bundle = .main) {
    self.bundle = bundle
    icon =
      bundle.url(forResource: "Foldy", withExtension: "icns")
      .flatMap { NSImage(contentsOf: $0) } ?? NSApp.applicationIconImage
  }

  private var version: String {
    guard let release = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    else { return "Development build" }
    guard let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String else {
      return "Version \(release)"
    }
    return "Version \(release) (\(build))"
  }

  private var copyright: String {
    bundle.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String
      ?? "Copyright © 2026 SimonLM."
  }

  private func color(_ light: Int, _ dark: Int) -> Color {
    Color(nsColor: NSColor(rgb: scheme == .dark ? dark : light))
  }

  var body: some View {
    let separator = color(0xe7e2d9, 0x45413b)
    let muted = color(0x746d65, 0xbcb5ab)
    VStack(spacing: 0) {
      HStack(alignment: .top, spacing: 36) {
        VStack(spacing: 18) {
          Image(nsImage: icon)
            .resizable().interpolation(.high).scaledToFit()
            .frame(width: 224, height: 224)
            .accessibilityHidden(true)
          Text(version).font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .frame(width: 224)

        VStack(alignment: .leading, spacing: 0) {
          Text("Foldy")
            .font(.system(size: 40, weight: .semibold, design: .rounded))
            .accessibilityAddTraits(.isHeader)
          separator.frame(height: 1).padding(.vertical, 24)
          Text("Concept & Development")
            .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
          Text("SimonLM").font(.system(size: 25, weight: .medium)).padding(.top, 5)
          VStack(alignment: .leading, spacing: 5) {
            Text(verbatim: copyright)
            HStack(spacing: 3) {
              Text("Licensed under the")
              Link("MIT License", destination: URL(string: "https://opensource.org/license/mit")!)
                .buttonStyle(.plain)
                .help("Read the MIT License")
            }
          }
          .font(.system(size: 12))
          .foregroundStyle(muted)
          .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
      }
      .textSelection(.enabled)
      .padding(.horizontal, 36)
      .padding(.top, 80)
      .padding(.bottom, 32)
      .frame(maxHeight: .infinity, alignment: .top)
      separator.frame(height: 1)
      HStack(spacing: 24) {
        AboutLink(
          "GitHub", symbol: "chevron.left.forwardslash.chevron.right",
          url: "https://github.com/masalaempire/meweb", border: separator)
        AboutLink("Website", symbol: "safari", url: "https://foldy.simonlm.one", border: separator)
        Spacer()
      }
      .padding(.horizontal, 36)
      .padding(.vertical, 18)
      .background(color(0xf5f2ed, 0x292825))
    }
    .foregroundStyle(color(0x302d2a, 0xf3efe9))
    .background(color(0xfcfbf8, 0x22211f))
    .ignoresSafeArea()
  }
}

private struct AboutLink: View {
  let title: String
  let symbol: String
  let destination: URL
  let border: Color
  @State private var hovered = false

  init(_ title: String, symbol: String, url: String, border: Color) {
    self.title = title
    self.symbol = symbol
    self.destination = URL(string: url)!
    self.border = border
  }

  var body: some View {
    Link(destination: destination) {
      HStack(spacing: 9) {
        Image(systemName: symbol)
          .font(.system(size: 15, weight: .medium))
          .frame(width: 36, height: 36)
          .background(hovered ? Color.accentColor.opacity(0.12) : .clear, in: Circle())
          .overlay(Circle().strokeBorder(hovered ? Color.accentColor : border))
          .accessibilityHidden(true)
        Text(title).font(.system(size: 12, weight: .medium))
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovered = $0 }
    .help(destination.absoluteString)
  }
}
