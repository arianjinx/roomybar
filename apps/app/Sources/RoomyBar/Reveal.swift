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

  private static func firstItem(of pid: pid_t) -> AXUIElement? {
    let application = AXUIElementCreateApplication(pid)
    _ = AXUIElementSetMessagingTimeout(application, 1)
    guard let value = attribute("AXExtrasMenuBar", of: application), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    let bar = unsafeBitCast(value, to: AXUIElement.self)
    return (attribute("AXChildren", of: bar) as? [AXUIElement])?.first
  }

  private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value
  }
}
