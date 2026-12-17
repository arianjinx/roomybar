import AppKit

/// Name and icon of an app by bundle id, whether or not it is running.
enum AppInfo {
  static func name(_ id: String) -> String {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
    return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
  }

  /// A private copy sized to `size`, so resizing never touches the image NSWorkspace caches.
  static func icon(_ id: String, size: CGFloat) -> NSImage? {
    guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id),
      let copy = NSWorkspace.shared.icon(forFile: url.path).copy() as? NSImage
    else { return nil }
    copy.size = NSSize(width: size, height: size)
    return copy
  }
}
