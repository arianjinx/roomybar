import Foundation

/// The text for `key` in the person's language, from the app's Localizable.strings, or `key` itself.
public func localized(_ key: String) -> String { Bundle.main.localizedString(forKey: key, value: nil, table: nil) }

/// The name of the System Settings › Privacy & Security list that holds the Accessibility permission, in
/// the person's language. macOS 27.0 to 27.2 call it Device Control and Data Access; 27.3 calls it System &
/// App Protection Override and gives the Accessibility name to a new list for assistive apps only. The link
/// anchor and the permission behind it never changed. Every text that sends the person to that list takes
/// its name from here.
public func accessibilityListName(macOS version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> String {
  version.majorVersion > 27 || (version.majorVersion == 27 && version.minorVersion >= 3)
    ? localized("System & App Protection Override") : localized("Device Control and Data Access")
}
