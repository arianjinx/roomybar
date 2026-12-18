import AppKit

/// Moves icons the way a person does on macOS 27: a ⌘-drag. MenuBarAgent keeps each icon where it was last dragged,
/// and saved places in an app's own defaults no longer count. Needs Accessibility, to read where icons sit and to
/// post the drag. The pointer goes back where it was after each drag.
enum MenuBarDrag {
  private static let steps = 12
  private static let stepPause = Duration.milliseconds(16)
  private static let settlePause = Duration.milliseconds(300)

  /// Where the leftmost icon drawn by any of `bundleIDs` sits on screen, or nil when none shows.
  static func frame(of bundleIDs: [String]) -> CGRect? {
    bundleIDs
      .flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
      .flatMap { Reveal.itemFrames(of: $0.processIdentifier) }
      .filter { frame in frame.width > 0 && NSScreen.screens.contains { $0.frame.minX <= frame.midX && frame.midX <= $0.frame.maxX } }
      .min { $0.minX < $1.minX }
  }

  static func drag(from start: CGPoint, to end: CGPoint) async {
    let home = CGEvent(source: nil)?.location ?? start
    let source = CGEventSource(stateID: .combinedSessionState)
    command(down: true, source)
    mouse(.mouseMoved, at: start, source, flags: [])
    mouse(.leftMouseDown, at: start, source)
    for step in 1...steps {
      try? await Task.sleep(for: stepPause)
      let t = CGFloat(step) / CGFloat(steps)
      mouse(.leftMouseDragged, at: CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t), source)
    }
    try? await Task.sleep(for: stepPause)
    mouse(.leftMouseUp, at: end, source)
    command(down: false, source)
    try? await Task.sleep(for: settlePause)
    CGWarpMouseCursorPosition(home)
  }

  private static func mouse(_ type: CGEventType, at point: CGPoint, _ source: CGEventSource?, flags: CGEventFlags = .maskCommand) {
    let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
    event?.flags = flags
    event?.post(tap: .cghidEventTap)
  }

  private static func command(down: Bool, _ source: CGEventSource?) {
    let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(55), keyDown: down)
    event?.flags = down ? .maskCommand : []
    event?.post(tap: .cghidEventTap)
  }
}
