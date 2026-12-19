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

/// Opens a hidden app's real menu over Accessibility. An app that made its item while its switch was on still lists it
/// in its own extras menu bar after the switch goes off, and pressing it opens its menu with no icon coming back.
enum Reveal {
  enum Result {
    case opened, needsAccessibility, notFound
  }

  static func running(_ app: TrackedApp) -> [NSRunningApplication] {
    ([app.id] + app.helpers).flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
  }

  /// How long an app gets to draw its menu or window after the press.
  private static let answerPause = Duration.milliseconds(400)

  /// Presses the app's icon, then looks for a new window of the app, its menu included. Some apps, such as a VPN
  /// client, answer only a real click on their icon, which a hidden icon cannot take; those are reopened instead,
  /// which shows their window. The press reports an error for a menu even when it opens, so its result is not used.
  static func open(_ app: TrackedApp) async -> Result {
    guard AXIsProcessTrusted() else { return .needsAccessibility }
    let processes = running(app)
    guard let item = processes.lazy.compactMap({ firstItem(of: $0.processIdentifier) }).first else { return .notFound }
    let pids = Set(processes.map(\.processIdentifier))
    let before = windows(of: pids)
    _ = AXUIElementPerformAction(item, "AXPress" as CFString)
    try? await Task.sleep(for: answerPause)
    guard windows(of: pids).isSubset(of: before), let url = processes.first?.bundleURL else { return .opened }
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    NSWorkspace.shared.openApplication(at: url, configuration: configuration, completionHandler: nil)
    return .opened
  }

  /// The numbers of the on-screen windows the processes own. Reading them needs no Screen Recording.
  private static func windows(of pids: Set<pid_t>) -> Set<Int> {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    return Set(list.compactMap { info in
      guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid) else { return nil }
      return info[kCGWindowNumber as String] as? Int
    })
  }

  static func requestAccessibility() {
    _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
  }

  /// Where a process's menu bar items sit on screen, empty without Accessibility.
  static func itemFrames(of pid: pid_t) -> [CGRect] {
    guard AXIsProcessTrusted() else { return [] }
    return items(of: pid).compactMap { item in
      guard let origin = attribute("AXPosition", of: item), CFGetTypeID(origin) == AXValueGetTypeID(),
        let size = attribute("AXSize", of: item), CFGetTypeID(size) == AXValueGetTypeID()
      else { return nil }
      var point = CGPoint.zero
      var extent = CGSize.zero
      guard AXValueGetValue(unsafeBitCast(origin, to: AXValue.self), .cgPoint, &point),
        AXValueGetValue(unsafeBitCast(size, to: AXValue.self), .cgSize, &extent)
      else { return nil }
      return CGRect(origin: point, size: extent)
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
