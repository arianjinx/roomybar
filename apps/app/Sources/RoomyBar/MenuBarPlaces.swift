import AppKit
import RoomyCore

/// Where other apps' status items sit, read and written in each app's own defaults domain with CFPreferences.
/// macOS saves an item's place as "NSStatusItem Preferred Position <autosave name>", a distance from the right edge,
/// and reads it only when the app launches.
enum MenuBarPlaces {
  static let prefix = "NSStatusItem Preferred Position "
  /// The width when Accessibility cannot tell: a square status item with its padding.
  static let usualWidth: Double = 24

  /// One status item: the domain and key its place is saved under, and that place.
  struct Item {
    let domain: String
    let key: String
    let position: Double?
    var id: String { domain + "\n" + key }
  }

  /// The status items of `app` and its helpers, left to right, with a place still waiting for its app to quit in
  /// place of the saved one. A family app with no saved place yet is listed under the name it saves with. Any other
  /// app with none has nothing RoomyBar can move, because its item's name is unknown.
  static func items(of app: TrackedApp, waiting: [String: [String: Double]]) -> [Item] {
    var found: [Item] = []
    for domain in [app.id] + app.helpers {
      CFPreferencesAppSynchronize(domain as CFString)
      let keys = CFPreferencesCopyKeyList(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String] ?? []
      for key in keys where key.hasPrefix(prefix) {
        let saved = (CFPreferencesCopyAppValue(key as CFString, domain as CFString) as? NSNumber)?.doubleValue
        found.append(Item(domain: domain, key: key, position: waiting[domain]?[key] ?? saved))
      }
    }
    if found.isEmpty, app.id.hasPrefix(Signature.bundlePrefix) {
      let key = prefix + String(app.id.dropFirst(Signature.bundlePrefix.count))
      found.append(Item(domain: app.id, key: key, position: waiting[app.id]?[key]))
    }
    return found.sorted { ($0.position ?? -1) > ($1.position ?? -1) }
  }

  /// The widest of the app's menu bar items, from Accessibility, or the usual width.
  static func width(of app: TrackedApp) -> Double {
    Reveal.running(app).flatMap { Reveal.itemWidths(of: $0.processIdentifier) }.max() ?? usualWidth
  }

  /// The place of the leftmost of Apple's own icons, such as Wi-Fi, Sound and Control Center, which RoomyBar never
  /// moves. Apps arranged right of it would sit between the system icons and the clock.
  static func systemEdge() -> Double {
    var edge = 0.0
    for domain in systemDomains {
      CFPreferencesAppSynchronize(domain as CFString)
      let keys = CFPreferencesCopyKeyList(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String] ?? []
      for key in keys where key.hasPrefix(prefix) {
        let name = key.dropFirst(prefix.count)
        let hidden = ["NSStatusItem Visible ", "NSStatusItem VisibleCC "].contains { visible in
          (CFPreferencesCopyAppValue(visible + name as CFString, domain as CFString) as? Bool) == false
        }
        guard !hidden, let place = (CFPreferencesCopyAppValue(key as CFString, domain as CFString) as? NSNumber)?.doubleValue else { continue }
        edge = max(edge, place)
      }
    }
    return edge
  }

  private static let systemDomains = ["com.apple.controlcenter", "com.apple.Spotlight", "com.apple.TextInputMenuAgent", "com.apple.systemuiserver"]

  static func write(_ places: [String: Double], in domain: String) {
    for (key, place) in places { CFPreferencesSetAppValue(key as CFString, place as NSNumber, domain as CFString) }
    CFPreferencesAppSynchronize(domain as CFString)
  }
}
