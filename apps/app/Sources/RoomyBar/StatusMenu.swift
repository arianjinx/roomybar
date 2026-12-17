import AppKit
import RoomyCore

/// The status item. A click opens the panel; a right-click or Control-click opens the menu.
/// The menu fills on its first open, so launch pays for the icon only.
final class StatusMenu: NSObject, NSMenuDelegate {
  private let item = Signature.shared.statusItem(length: NSStatusItem.squareLength)
  private let menu = NSMenu()
  private unowned let controller: Controller

  init(controller: Controller) {
    self.controller = controller
    super.init()
    menu.delegate = self
    item.button?.image = Glyph.menuBarSections.menuBarImage(label: "RoomyBar")
    item.button?.target = self
    item.button?.action = #selector(clicked)
    item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
  }

  /// Where the icon sits on screen, or nil before AppKit has placed it.
  var anchor: NSRect? { item.button?.window?.frame }

  func menuNeedsUpdate(_ menu: NSMenu) {
    guard menu.items.isEmpty else { return }
    let show = NSMenuItem(title: localized("Show Hidden Apps"), action: #selector(showPanel), keyEquivalent: "")
    show.target = self
    menu.addItem(show)
    let settings = NSMenuItem(title: localized("Settings…"), action: #selector(openSettings), keyEquivalent: ",")
    settings.target = self
    Signature.shared.menuFooter(settings: settings).forEach(menu.addItem)
  }

  func menuWillOpen(_ menu: NSMenu) { Signature.shared.refresh() }

  @objc private func clicked() {
    let event = NSApp.currentEvent
    let secondary = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
    guard secondary else { return controller.togglePanel() }
    controller.closePanel()
    menuNeedsUpdate(menu)
    item.menu = menu
    item.button?.performClick(nil)
    item.menu = nil
  }

  @objc private func showPanel() { controller.showPanel() }
  @objc private func openSettings() { controller.openSettings() }
}
