import Foundation

/// Settings > Reset to Defaults… clears every key the app saved in its own defaults domain, except what
/// the menubar standard owns: the icon's spot ("NSStatusItem Preferred Position <name>") and the record
/// that the login item was set up, so a reset never moves the icon or adds it back to Login Items.
/// The same file ships in each of the maker's menubar apps.
public enum ResetToDefaults {
  public static func keeps(_ key: String) -> Bool {
    key.hasPrefix("NSStatusItem Preferred Position ") || key == "loginItemConfigured"
  }

  public static func run(
    _ defaults: UserDefaults = .standard,
    domain: String = Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName
  ) {
    let saved = defaults.persistentDomain(forName: domain) ?? [:]
    defaults.setPersistentDomain(saved.filter { keeps($0.key) }, forName: domain)
  }
}
