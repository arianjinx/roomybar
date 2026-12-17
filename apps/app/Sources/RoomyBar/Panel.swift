import AppKit
import RoomyCore

/// The drop-down under the icon: one row for each hidden app that is running. A click opens that app's real menu.
final class Panel: NSObject {
  private static let width: CGFloat = 240
  private static let rowHeight: CGFloat = 28
  private static let inset: CGFloat = 8
  /// A click on the icon while the panel is open reaches the outside-click monitor first; this keeps it from reopening.
  private static let reopenGuard: TimeInterval = 0.25

  private let window: NSPanel
  private let content = NSVisualEffectView()
  private let stack = NSStackView()
  private unowned let controller: Controller
  private var monitor: Any?
  private var closedByClickAt: TimeInterval = 0
  private var openable: [TrackedApp] = []

  init(controller: Controller) {
    self.controller = controller
    window = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 100), styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: true)
    super.init()
    window.level = .popUpMenu
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = true
    window.isReleasedWhenClosed = false
    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    content.material = .menu
    content.blendingMode = .behindWindow
    content.state = .active
    content.wantsLayer = true
    content.layer?.cornerRadius = 10
    content.layer?.masksToBounds = true
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 2
    stack.edgeInsets = NSEdgeInsets(top: Self.inset, left: Self.inset, bottom: Self.inset, right: Self.inset)
    stack.translatesAutoresizingMaskIntoConstraints = false
    content.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      stack.topAnchor.constraint(equalTo: content.topAnchor),
      stack.widthAnchor.constraint(equalToConstant: Self.width),
    ])
    window.contentView = content
  }

  func toggle(below anchor: NSRect?) {
    if window.isVisible {
      close()
    } else if ProcessInfo.processInfo.systemUptime - closedByClickAt > Self.reopenGuard {
      show(below: anchor)
    }
  }

  func show(below anchor: NSRect?) {
    rebuild()
    window.setContentSize(stack.fittingSize)
    position(below: anchor)
    window.orderFrontRegardless()
    guard monitor == nil else { return }
    monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [unowned self] _ in
      MainActor.assumeIsolated {
        closedByClickAt = ProcessInfo.processInfo.systemUptime
        close()
      }
    }
  }

  func close() {
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    window.orderOut(nil)
  }

  @objc private func openApp(_ sender: NSButton) {
    guard openable.indices.contains(sender.tag) else { return }
    let app = openable[sender.tag]
    close()
    controller.open(app)
  }

  @objc private func openSettings() { controller.openSettings() }
  @objc private func allowAccessibility() { Reveal.requestAccessibility() }

  @objc private func allowList() {
    if controller.requestListAccess() { showAfterAccess() } else if controller.listAccessError != nil { controller.openSettings() }
  }

  private func showAfterAccess() { controller.showPanel() }

  private func rebuild() {
    for view in stack.arrangedSubviews {
      stack.removeArrangedSubview(view)
      view.removeFromSuperview()
    }
    let apps = controller.hiddenApps()
    openable = (apps ?? []).map(\.app)
    add(caption(localized("Hidden Apps")))
    if let apps {
      for (tag, hidden) in apps.enumerated() { add(appRow(hidden, tag: tag)) }
      if apps.isEmpty { add(note(localized("Nothing is hidden yet."))) }
      if !controller.hasAccessibility {
        add(note(localized("RoomyBar needs Accessibility to open a hidden app's menu.")))
        add(button(localized("Allow Accessibility…"), #selector(allowAccessibility)))
      }
    } else {
      add(note(localized("RoomyBar needs access to the menu bar list to hide apps.")))
      add(button(localized("Allow Access…"), #selector(allowList)))
    }
    add(button(localized("Arrange…"), #selector(openSettings)))
  }

  private func add(_ view: NSView) {
    stack.addArrangedSubview(view)
    view.widthAnchor.constraint(equalToConstant: Self.width - 2 * Self.inset).isActive = true
  }

  private func appRow(_ hidden: HiddenApp, tag: Int) -> NSButton {
    let row = button(hidden.name, #selector(openApp(_:)))
    row.image = AppInfo.icon(hidden.app.id, size: 20)
    row.imagePosition = .imageLeading
    row.imageHugsTitle = true
    row.tag = tag
    return row
  }

  private func button(_ title: String, _ action: Selector) -> NSButton {
    let button = NSButton(title: title, target: self, action: action)
    button.alignment = .left
    button.bezelStyle = .recessed
    button.showsBorderOnlyWhileMouseInside = true
    button.heightAnchor.constraint(equalToConstant: Self.rowHeight).isActive = true
    return button
  }

  private func caption(_ text: String) -> NSTextField {
    let label = NSTextField(labelWithString: text)
    label.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
    label.textColor = .secondaryLabelColor
    return label
  }

  private func note(_ text: String) -> NSTextField {
    let label = NSTextField(wrappingLabelWithString: text)
    label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    label.textColor = .secondaryLabelColor
    label.preferredMaxLayoutWidth = Self.width - 2 * Self.inset
    return label
  }

  /// Hangs the panel under the icon, or at the top right of the main screen before AppKit has placed the icon.
  private func position(below anchor: NSRect?) {
    let placed = anchor.flatMap { $0.origin == .zero ? nil : $0 }
    let screens = NSScreen.screens
    let screen = placed.flatMap { rect in screens.first { $0.frame.contains(NSPoint(x: rect.midX, y: rect.midY)) } }
      ?? NSScreen.main ?? screens.first
    guard let visible = screen?.visibleFrame else { return }
    let size = window.frame.size
    let midX = placed?.midX ?? visible.maxX - size.width / 2 - 12
    let x = min(max(midX - size.width / 2, visible.minX + 8), visible.maxX - size.width - 8)
    let top = min(visible.maxY, placed?.minY ?? visible.maxY) - 4
    window.setFrameOrigin(NSPoint(x: x, y: top - size.height))
  }
}
