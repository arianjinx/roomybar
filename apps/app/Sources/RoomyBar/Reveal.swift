import AppKit
import RoomyCore

/// An app in the Hidden section that is running, so the panel can open its menu.
struct HiddenApp {
  let app: TrackedApp
  let name: String

  init?(_ app: TrackedApp) {
    guard !Reveal.running(app).isEmpty else { return nil }
    self.app = app
    name = AppInfo.name(app.id)
  }
}

/// Opens a hidden app's real menu over Accessibility. The app's own extras menu bar still lists its items
/// while the switch is off, and pressing one opens its menu where the icon was last drawn, with no icon coming back.
enum Reveal {
  enum Result {
    case opened, needsAccessibility, notFound
  }

  static func running(_ app: TrackedApp) -> [NSRunningApplication] {
    ([app.id] + app.helpers).flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
  }

  static func open(_ app: TrackedApp) -> Result {
    guard AXIsProcessTrusted() else { return .needsAccessibility }
    for process in running(app) {
      guard let item = firstItem(of: process.processIdentifier) else { continue }
      if AXUIElementPerformAction(item, "AXPress" as CFString) == .success { return .opened }
    }
    return .notFound
  }

  static func requestAccessibility() {
    _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
  }

  /// The widths of a process's menu bar items, empty without Accessibility.
  static func itemWidths(of pid: pid_t) -> [Double] {
    guard AXIsProcessTrusted() else { return [] }
    return items(of: pid).compactMap { item in
      guard let value = attribute("AXSize", of: item), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
      var size = CGSize.zero
      return AXValueGetValue(unsafeBitCast(value, to: AXValue.self), .cgSize, &size) ? Double(size.width) : nil
    }
  }

  private static func firstItem(of pid: pid_t) -> AXUIElement? { items(of: pid).first }

  private static func items(of pid: pid_t) -> [AXUIElement] {
    let application = AXUIElementCreateApplication(pid)
    _ = AXUIElementSetMessagingTimeout(application, 1)
    guard let value = attribute("AXExtrasMenuBar", of: application), CFGetTypeID(value) == AXUIElementGetTypeID() else { return [] }
    let bar = unsafeBitCast(value, to: AXUIElement.self)
    return attribute("AXChildren", of: bar) as? [AXUIElement] ?? []
  }

  private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value
  }
}
